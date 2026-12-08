import 'package:get/get.dart';
import '../../../data/repositories/history_repository.dart';
import '../../../data/repositories/referral_repository.dart';
import '../controllers/referrals_controller.dart';

class ReferralsBinding extends Bindings {
  @override
  void dependencies() {
    if (!Get.isRegistered<ReferralRepository>()) {
      Get.lazyPut<ReferralRepository>(() => ReferralRepository());
    }
    if (!Get.isRegistered<HistoryRepository>()) {
      Get.lazyPut<HistoryRepository>(() => HistoryRepository());
    }
    Get.lazyPut<ReferralsController>(() => ReferralsController());
  }
}
