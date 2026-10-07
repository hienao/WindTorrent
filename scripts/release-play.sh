#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
PUBSPEC_FILE="$PROJECT_DIR/pubspec.yaml"
GRADLE_INIT_SCRIPT="$PROJECT_DIR/android/gradle/aliyun-mirrors.init.gradle"
EDITION="all"
TRACK="internal"
RELEASE_STATUS="completed"
BUILD_ONLY=false
SKIP_CHECKS=false
REUSE_VERSION=false
VERSION_NAME=""
VERSION_CODE=""
VERSION_CODE_WAS_EXPLICIT=false
ALLOW_VERSION_CODE_GAP=false
RELEASE_NOTES_DIR=""
SUPPORTED_RELEASE_NOTE_LOCALES=("en-US" "zh-CN" "ja-JP")
PLAY_MAX_VERSION_CODE=2100000000

usage() {
    printf '%s\n' \
        '本地构建或发布 WindTorrent Free / Pro。' \
        '' \
        '用法：' \
        '  ./scripts/release-play.sh [versionName] [选项]' \
        '' \
        '选项：' \
        '  --version-code CODE   指定 Android versionCode；默认只允许当前值 +1' \
        '  --allow-version-code-gap 允许 versionCode 跨号；仅用于已核实 Play 远端' \
        '                          最高值后的恢复操作' \
        '  --edition VALUE       all、free 或 pro，默认 all' \
        '  --track VALUE         Play 轨道，默认 internal' \
        '  --status VALUE        completed 或 draft，默认 completed' \
        '  --release-notes-dir DIR 多语言更新说明目录，默认使用' \
        '                          docs/play-store/release-notes/<版本号>' \
        '  --reuse-version       使用 pubspec.yaml 中的当前版本' \
        '  --build-only          只检查并构建，不上传 Google Play' \
        '  --skip-checks         跳过 Analyze 和 Flutter 测试' \
        '  -h, --help            显示帮助'
}

fail() {
    printf '错误：%s\n' "$*" >&2
    exit 1
}

validate_version_code() {
    local label="$1"
    local value="$2"

    [[ "$value" =~ ^[1-9][0-9]*$ ]] || fail "$label 必须为正整数且不能包含前导零"
    (( ${#value} <= ${#PLAY_MAX_VERSION_CODE} )) || \
        fail "$label 不能超过 Google Play 上限 $PLAY_MAX_VERSION_CODE"
    (( value <= PLAY_MAX_VERSION_CODE )) || \
        fail "$label 不能超过 Google Play 上限 $PLAY_MAX_VERSION_CODE"
}

require_env() {
    local name="$1"
    [[ -n "${!name:-}" ]] || fail "缺少环境变量 $name"
}

resolve_project_path() {
    local path="$1"
    if [[ "$path" == /* ]]; then
        printf '%s\n' "$path"
    else
        printf '%s\n' "$PROJECT_DIR/$path"
    fi
}

validate_release_notes() {
    local notes_dir="$1"
    local locale
    local source_file
    local character_count

    [[ -d "$notes_dir" ]] || fail "找不到更新说明目录：$notes_dir"
    for locale in "${SUPPORTED_RELEASE_NOTE_LOCALES[@]}"; do
        source_file="$notes_dir/$locale.txt"
        [[ -s "$source_file" ]] || fail "缺少或为空的更新说明：$source_file"
        character_count="$(wc -m < "$source_file" | tr -d '[:space:]')"
        [[ "$character_count" =~ ^[0-9]+$ ]] || fail "无法统计更新说明长度：$source_file"
        (( character_count <= 500 )) || fail "$source_file 超过 Google Play 的 500 字符限制"
    done
}

stage_release_notes() {
    local notes_dir="$1"
    local locale
    local target_dir

    for locale in "${SUPPORTED_RELEASE_NOTE_LOCALES[@]}"; do
        target_dir="$PROJECT_DIR/android/app/src/main/play/release-notes/$locale"
        mkdir -p "$target_dir"
        cp "$notes_dir/$locale.txt" "$target_dir/$TRACK.txt"
    done
}

current_version() {
    awk -F: '/^version:/ { value=$2; gsub(/[[:space:]]/, "", value); print value; exit }' "$PUBSPEC_FILE"
}

set_version() {
    local value="$1"
    local temp_file
    temp_file="$(mktemp "$PUBSPEC_FILE.tmp.XXXXXX")"
    awk -v value="$value" '/^version:/ { print "version: " value; next } { print }' \
        "$PUBSPEC_FILE" > "$temp_file"
    mv "$temp_file" "$PUBSPEC_FILE"
}

resolve_java() {
    if java -version >/dev/null 2>&1; then
        local detected_java_home
        detected_java_home="$(java -XshowSettings:properties -version 2>&1 | \
            awk -F= '/^[[:space:]]*java.home =/ { value=$2; sub(/^[[:space:]]+/, "", value); print value; exit }')"
        [[ -n "$detected_java_home" && -x "$detected_java_home/bin/java" ]] || \
            fail 'Java 可执行，但无法确定 JAVA_HOME。'
        export JAVA_HOME="$detected_java_home"
        export PATH="$JAVA_HOME/bin:$PATH"
        return
    fi
    local studio_jdk='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
    [[ -x "$studio_jdk/bin/java" ]] || fail '找不到 Java；请安装 JDK 21 或 Android Studio。'
    export JAVA_HOME="$studio_jdk"
    export PATH="$JAVA_HOME/bin:$PATH"
}

audit_pro_artifact() {
    local android_sdk
    local dependency_report
    local dexdump
    local dex_file
    local dex_name
    local pro_apk
    local merged_manifest

    dependency_report="$(mktemp -t windtorrent-pro-dependencies.XXXXXX)"
    "$PROJECT_DIR/android/gradlew" -p "$PROJECT_DIR/android" \
        --init-script "$GRADLE_INIT_SCRIPT" \
        :app:dependencies --configuration proReleaseRuntimeClasspath > "$dependency_report"
    if grep -Eiq 'play-services-ads|user-messaging-platform|google-mobile-ads|google_mobile_ads' "$dependency_report"; then
        rm -f "$dependency_report"
        fail 'Pro 运行时依赖中发现广告 SDK。'
    fi
    rm -f "$dependency_report"

    pro_apk="$PROJECT_DIR/build/app/outputs/apk/pro/release/app-pro-release.apk"
    [[ -s "$pro_apk" ]] || fail "找不到 Pro APK：$pro_apk"
    android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
    [[ -n "$android_sdk" ]] || fail '找不到 Android SDK；请设置 ANDROID_HOME。'
    dexdump="$(find "$android_sdk/build-tools" -type f -name dexdump -print | sort -V | tail -1)"
    [[ -x "$dexdump" ]] || fail 'Android SDK 中找不到 dexdump。'
    while IFS= read -r dex_name; do
        dex_file="$(mktemp -t windtorrent-pro-dex.XXXXXX)"
        unzip -p "$pro_apk" "$dex_name" > "$dex_file"
        if "$dexdump" "$dex_file" | \
            grep -Eq "Class descriptor.*Lcom/google/android/(gms/ads|ump)"; then
            rm -f "$dex_file"
            fail 'Pro APK 中发现广告 SDK 类。'
        fi
        rm -f "$dex_file"
    done < <(unzip -Z1 "$pro_apk" | grep -E '^classes[0-9]*\.dex$')

    merged_manifest="$(find "$PROJECT_DIR/build/app/intermediates/merged_manifests/proRelease" \
        -name AndroidManifest.xml -type f -print -quit 2>/dev/null || true)"
    [[ -n "$merged_manifest" ]] || fail '找不到 Pro 合并后的 AndroidManifest.xml。'
    if grep -Eq 'com.google.android.gms.ads.APPLICATION_ID|com.google.android.gms.permission.AD_ID|ACCESS_ADSERVICES_(AD_ID|ATTRIBUTION)' "$merged_manifest"; then
        fail 'Pro Manifest 中发现广告 metadata 或权限。'
    fi
    grep -A2 'android:name="google_analytics_adid_collection_enabled"' "$merged_manifest" | \
        grep -q 'android:value="false"' || \
        fail 'Pro Manifest 未显式关闭 Firebase Analytics Advertising ID 收集。'
    grep -A2 'android:name="google_analytics_default_allow_ad_personalization_signals"' "$merged_manifest" | \
        grep -q 'android:value="false"' || \
        fail 'Pro Manifest 未显式关闭 Firebase Analytics 广告个性化信号。'
    grep -q 'com.android.vending.CHECK_LICENSE' "$merged_manifest" || \
        fail 'Pro Manifest 缺少 Google Play 许可权限。'
    grep -q 'package="com.hienao.windtorrent.pro"' "$merged_manifest" || \
        fail 'Pro APK 包名不正确。'
}

verify_bundle_dart_libraries() {
    local edition="$1"
    local variant
    local bundle
    local entry
    local abi
    local stripped_library
    local library_count=0

    if [[ "$edition" == 'free' ]]; then
        variant='Free'
    else
        variant='Pro'
    fi
    bundle="$PROJECT_DIR/build/app/outputs/bundle/${edition}Release/app-${edition}-release.aab"
    [[ -s "$bundle" ]] || fail "找不到 ${variant} AAB：$bundle"

    while IFS= read -r entry; do
        abi="${entry#base/lib/}"
        abi="${abi%/libapp.so}"
        stripped_library="$PROJECT_DIR/build/app/intermediates/stripped_native_libs/${edition}Release/strip${variant}ReleaseDebugSymbols/out/lib/$abi/libapp.so"
        [[ -s "$stripped_library" ]] || fail "找不到本轮 ${variant} 构建的 Dart 库：$stripped_library"
        unzip -p "$bundle" "$entry" | cmp -s "$stripped_library" - || \
            fail "${variant} AAB 的 $abi Dart 库与本轮构建产物不一致"
        library_count=$((library_count + 1))
    done < <(unzip -Z1 "$bundle" | grep -E '^base/lib/[^/]+/libapp\.so$')
    (( library_count > 0 )) || fail "${variant} AAB 不包含 Dart 库"
    printf '%s AAB 已核对 %s 个架构的 Dart 库。\n' "$variant" "$library_count"
}

POSITIONAL=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --version-code)
            [[ $# -ge 2 ]] || fail '--version-code 需要参数'
            VERSION_CODE="$2"
            VERSION_CODE_WAS_EXPLICIT=true
            shift 2
            ;;
        --allow-version-code-gap)
            ALLOW_VERSION_CODE_GAP=true
            shift
            ;;
        --edition)
            [[ $# -ge 2 ]] || fail '--edition 需要参数'
            EDITION="$2"
            shift 2
            ;;
        --track)
            [[ $# -ge 2 ]] || fail '--track 需要参数'
            TRACK="$2"
            shift 2
            ;;
        --status)
            [[ $# -ge 2 ]] || fail '--status 需要参数'
            RELEASE_STATUS="$2"
            shift 2
            ;;
        --release-notes-dir)
            [[ $# -ge 2 ]] || fail '--release-notes-dir 需要参数'
            RELEASE_NOTES_DIR="$2"
            shift 2
            ;;
        --reuse-version) REUSE_VERSION=true; shift ;;
        --build-only) BUILD_ONLY=true; shift ;;
        --skip-checks) SKIP_CHECKS=true; shift ;;
        -h|--help) usage; exit 0 ;;
        --*) fail "未知选项 $1" ;;
        *) POSITIONAL+=("$1"); shift ;;
    esac
done

[[ "$EDITION" == 'all' || "$EDITION" == 'free' || "$EDITION" == 'pro' ]] || \
    fail '--edition 只能是 all、free 或 pro'
[[ "$RELEASE_STATUS" == 'completed' || "$RELEASE_STATUS" == 'draft' ]] || \
    fail '--status 只能是 completed 或 draft'
(( ${#POSITIONAL[@]} <= 1 )) || fail '只能指定一个 versionName'
if [[ "$ALLOW_VERSION_CODE_GAP" == true && "$VERSION_CODE_WAS_EXPLICIT" != true ]]; then
    fail '--allow-version-code-gap 必须与 --version-code CODE 一起使用'
fi

existing_version="$(current_version)"
[[ "$existing_version" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]] || \
    fail "pubspec.yaml 版本格式无效：$existing_version"
existing_name="${BASH_REMATCH[1]}"
existing_code="${BASH_REMATCH[2]}"
validate_version_code '当前 versionCode' "$existing_code"

if [[ "$REUSE_VERSION" == true ]]; then
    [[ ${#POSITIONAL[@]} == 0 && "$VERSION_CODE_WAS_EXPLICIT" != true && "$ALLOW_VERSION_CODE_GAP" != true ]] || \
        fail '--reuse-version 不能同时指定新版本'
    VERSION_NAME="$existing_name"
    VERSION_CODE="$existing_code"
else
    [[ ${#POSITIONAL[@]} == 1 ]] || fail '请指定 versionName，或使用 --reuse-version'
    VERSION_NAME="${POSITIONAL[0]}"
    [[ "$VERSION_NAME" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 'versionName 必须为 x.y.z'
    VERSION_CODE="${VERSION_CODE:-$((existing_code + 1))}"
    validate_version_code 'versionCode' "$VERSION_CODE"
    (( VERSION_CODE > existing_code )) || fail 'versionCode 必须大于当前值'
    if (( VERSION_CODE > existing_code + 1 )) && [[ "$ALLOW_VERSION_CODE_GAP" != true ]]; then
        fail "versionCode 从 $existing_code 跳到 ${VERSION_CODE}；核实 Play 远端最高值后，使用 --allow-version-code-gap 显式放行"
    fi
fi

if [[ -z "$RELEASE_NOTES_DIR" ]]; then
    RELEASE_NOTES_DIR="$PROJECT_DIR/docs/play-store/release-notes/$VERSION_NAME"
else
    RELEASE_NOTES_DIR="$(resolve_project_path "$RELEASE_NOTES_DIR")"
fi
validate_release_notes "$RELEASE_NOTES_DIR"
stage_release_notes "$RELEASE_NOTES_DIR"

resolve_java
for name in ANDROID_KEYSTORE_FILE ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS ANDROID_KEY_PASSWORD; do
    require_env "$name"
done
[[ -f "$ANDROID_KEYSTORE_FILE" ]] || fail "签名文件不存在：$ANDROID_KEYSTORE_FILE"
if [[ "$EDITION" == 'all' || "$EDITION" == 'free' ]]; then
    require_env WINDTORRENT_FREE_ADMOB_APP_ID
    require_env WINDTORRENT_FREE_ADMOB_OVERVIEW_AD_UNIT_ID
fi
if [[ "$EDITION" == 'all' || "$EDITION" == 'pro' ]]; then
    require_env WINDTORRENT_PRO_LICENSE_PUBLIC_KEY
fi
if [[ "$BUILD_ONLY" != true ]]; then
    require_env PLAY_SERVICE_ACCOUNT_FILE
    [[ -f "$PLAY_SERVICE_ACCOUNT_FILE" ]] || fail "Play 凭证不存在：$PLAY_SERVICE_ACCOUNT_FILE"
fi

if [[ "$REUSE_VERSION" != true ]]; then
    set_version "$VERSION_NAME+$VERSION_CODE"
fi

printf '更新说明：%s（%s）\n' \
    "$RELEASE_NOTES_DIR" "${SUPPORTED_RELEASE_NOTE_LOCALES[*]}"

cd "$PROJECT_DIR"
flutter clean
flutter pub get
if [[ "$SKIP_CHECKS" != true ]]; then
    dart analyze
    flutter test
fi

"$PROJECT_DIR/android/gradlew" -p "$PROJECT_DIR/android" \
    --init-script "$GRADLE_INIT_SCRIPT" \
    --no-build-cache :app:clean

gradle_tasks=()
if [[ "$EDITION" == 'all' || "$EDITION" == 'free' ]]; then
    gradle_tasks+=(":app:assembleFreeRelease" ":app:bundleFreeRelease")
fi
if [[ "$EDITION" == 'all' || "$EDITION" == 'pro' ]]; then
    gradle_tasks+=(":app:assembleProRelease" ":app:bundleProRelease")
fi
"$PROJECT_DIR/android/gradlew" -p "$PROJECT_DIR/android" \
    --init-script "$GRADLE_INIT_SCRIPT" \
    --no-build-cache --rerun-tasks \
    "${gradle_tasks[@]}"

if [[ "$EDITION" == 'all' || "$EDITION" == 'free' ]]; then
    verify_bundle_dart_libraries free
fi
if [[ "$EDITION" == 'all' || "$EDITION" == 'pro' ]]; then
    verify_bundle_dart_libraries pro
fi

if [[ "$EDITION" == 'all' || "$EDITION" == 'pro' ]]; then
    audit_pro_artifact
fi

printf '本地产物检查完成：WindTorrent %s，%s+%s。\n' "$EDITION" "$VERSION_NAME" "$VERSION_CODE"
if [[ "$BUILD_ONLY" == true ]]; then
    exit 0
fi

publish_tasks=()
if [[ "$EDITION" == 'all' || "$EDITION" == 'free' ]]; then
    publish_tasks+=(":app:publishFreeReleaseBundle")
fi
if [[ "$EDITION" == 'all' || "$EDITION" == 'pro' ]]; then
    publish_tasks+=(":app:publishProReleaseBundle")
fi
for publish_task in "${publish_tasks[@]}"; do
    "$PROJECT_DIR/android/gradlew" -p "$PROJECT_DIR/android" "$publish_task" \
        --init-script "$GRADLE_INIT_SCRIPT" \
        --track "$TRACK" \
        --release-status "$RELEASE_STATUS" \
        --release-name "WindTorrent $VERSION_NAME" \
        --rerun
done

printf 'Google Play 上传完成：%s，%s。\n' "$TRACK" "$RELEASE_STATUS"
