import 'package:windwalker/features/update/data/update_service.dart';
import 'package:windwalker/features/update/domain/update_check_result.dart';

class DisabledUpdateService implements UpdateService {
  const DisabledUpdateService();

  @override
  bool get supportsUpdateChecks => false;

  @override
  UpdateSource get source => UpdateSource.disabled;

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    return const UpdateCheckResult.unsupported();
  }

  @override
  Future<void> openUpdatePage(UpdateCheckResult result) {
    throw StateError('Updates are disabled for this distribution channel.');
  }
}
