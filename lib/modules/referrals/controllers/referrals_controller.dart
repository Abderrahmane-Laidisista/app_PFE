import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/services/auth_service.dart';
import '../../../data/models/diagnosis_history.dart';
import '../../../data/models/public_doctor.dart';
import '../../../data/models/referral_model.dart';
import '../../../data/repositories/history_repository.dart';
import '../../../data/repositories/referral_repository.dart';

class ReferralsController extends GetxController {
  final ReferralRepository _repo = Get.find<ReferralRepository>();
  final HistoryRepository _historyRepo = Get.find<HistoryRepository>();
  final AuthService _auth = Get.find<AuthService>();

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final sentReferrals = <ReferralModel>[].obs;
  final receivedReferrals = <ReferralModel>[].obs;
  final specialists = <PublicDoctor>[].obs;
  final availableAnalyses = <DiagnosisHistoryItem>[].obs;
  final isLoading = false.obs;
  final isLoadingAnalyses = false.obs;
  final isSubmitting = false.obs;
  bool _isRefreshing = false;

  bool get isDoctor => _auth.isDoctor;

  // New referral form state
  final analysisId = ''.obs;
  final selectedSpecialistId = RxnString();
  final referralNoteController = TextEditingController();
  final predictedClass = ''.obs;
  final confidence = 0.0.obs;
  final riskLevel = ''.obs;
  final imageUrl = RxnString();
  final selectedLesionTag = ''.obs;
  final selectedPatientId = ''.obs;

  bool isValidAnalysisId(String? id) {
    if (id == null) return false;
    return _uuidRegex.hasMatch(id.trim());
  }

  @override
  void onInit() {
    super.onInit();
    applyArguments(Get.arguments);
    loadData();
  }

  /// Applies route arguments even if the controller was already mounted in MainLayout.
  void applyArguments(dynamic args) {
    if (args is! Map) return;

    final rawId = args['analysisId']?.toString().trim() ?? '';
    if (rawId.isNotEmpty && rawId.toLowerCase() != 'null' && isValidAnalysisId(rawId)) {
      analysisId.value = rawId;
      predictedClass.value = args['predictedClass']?.toString() ?? '';
      final rawConf = args['confidence'];
      confidence.value = rawConf is num ? rawConf.toDouble() : 0.0;
      riskLevel.value = args['riskLevel']?.toString() ?? '';
      imageUrl.value = args['imageUrl']?.toString();
      selectedLesionTag.value = args['lesionTag']?.toString() ?? '';
      selectedPatientId.value = args['patientId']?.toString() ?? '';
    } else if (args['action'] == 'create') {
      clearSelectedAnalysis();
    }
  }

  void selectAnalysisById(String? id) {
    if (id == null || id.trim().isEmpty) {
      clearSelectedAnalysis();
      return;
    }

    final match = availableAnalyses.firstWhereOrNull((item) => item.id == id);
    if (match != null) {
      analysisId.value = match.id;
      predictedClass.value = match.diagnosis;
      confidence.value = match.confidence;
      riskLevel.value = match.riskLevel;
      imageUrl.value = match.imageUrl;
      selectedLesionTag.value = match.lesionTag ?? '';
      selectedPatientId.value = match.patientId ?? '';
    } else if (isValidAnalysisId(id)) {
      analysisId.value = id.trim();
    }
  }

  void clearSelectedAnalysis() {
    analysisId.value = '';
    predictedClass.value = '';
    confidence.value = 0.0;
    riskLevel.value = '';
    imageUrl.value = null;
    selectedLesionTag.value = '';
    selectedPatientId.value = '';
  }

  Future<void> loadData() async {
    isLoading.value = true;
    try {
      await Future.wait([
        loadSentReferrals(),
        loadReceivedReferrals(),
        loadSpecialists(),
        loadAvailableAnalyses(),
      ]);
    } finally {
      isLoading.value = false;
    }
  }

  /// Refreshes referral lists and recent analyses when opening/switching to the tab.
  Future<void> refreshForTab() async {
    if (isLoading.value || _isRefreshing) return;
    _isRefreshing = true;
    try {
      await Future.wait([
        loadSentReferrals(),
        loadReceivedReferrals(),
        loadAvailableAnalyses(),
        if (specialists.isEmpty) loadSpecialists(),
      ]);
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> loadAvailableAnalyses() async {
    isLoadingAnalyses.value = true;
    try {
      final list = await _historyRepo.getAnalyses(page: 1, pageSize: 50);
      final seen = <String>{};
      final valid = <DiagnosisHistoryItem>[];
      for (final item in list) {
        if (isValidAnalysisId(item.id) && seen.add(item.id)) {
          valid.add(item);
        }
      }
      availableAnalyses.value = valid;
    } catch (e) {
      debugPrint('❌ Error loading analyses for referral: $e');
    } finally {
      isLoadingAnalyses.value = false;
    }
  }

  Future<void> loadSentReferrals() async {
    try {
      final list = await _repo.getSentReferrals();
      sentReferrals.value = list;
    } catch (e) {
      debugPrint('❌ Error loading sent referrals: $e');
    }
  }

  Future<void> loadReceivedReferrals() async {
    try {
      final list = await _repo.getReceivedReferrals();
      receivedReferrals.value = list;
    } catch (e) {
      debugPrint('❌ Error loading received referrals: $e');
    }
  }

  Future<void> loadSpecialists() async {
    try {
      final list = await _repo.getPublicDoctors(doctorType: 'specialist_dermatologist');
      specialists.value = list;
    } catch (e) {
      debugPrint('❌ Error loading specialists: $e');
    }
  }

  Future<bool> submitReferral() async {
    if (analysisId.value.isEmpty || !isValidAnalysisId(analysisId.value)) {
      Get.snackbar(
        'Analysis Required',
        'Please select a saved skin lesion analysis before dispatching.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
    final note = referralNoteController.text.trim();
    if (note.isEmpty) {
      Get.snackbar(
        'Note Required',
        'Please enter a clinical referral note for the specialist.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
    if (note.length < 5) {
      Get.snackbar(
        'Note Too Short',
        'Please enter at least 5 characters describing your clinical question.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }

    isSubmitting.value = true;
    try {
      final req = ReferralCreateRequest(
        analysisId: analysisId.value,
        specialistId: selectedSpecialistId.value,
        referralNote: note,
      );

      final created = await _repo.createReferral(req);
      sentReferrals.insert(0, created);
      referralNoteController.clear();
      selectedSpecialistId.value = null;
      clearSelectedAnalysis();

      Get.snackbar(
        'Referral Dispatched',
        'Tele-expertise case successfully dispatched to specialist dermatologist.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
      return true;
    } catch (e) {
      Get.snackbar(
        'Referral Failed',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<void> respondToReferral({
    required String referralId,
    required String responseText,
    String status = 'completed',
  }) async {
    isSubmitting.value = true;
    try {
      final req = ReferralRespondRequest(
        status: status,
        specialistResponse: responseText,
      );

      final updated = await _repo.respondReferral(referralId, req);

      final idx = receivedReferrals.indexWhere((r) => r.id == referralId);
      if (idx != -1) {
        receivedReferrals[idx] = updated;
      }

      Get.back(); // close modal
      Get.snackbar(
        'Response Submitted',
        'Specialist opinion successfully saved and transmitted to referring GP.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } catch (e) {
      Get.snackbar(
        'Error',
        'Failed to submit response: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      isSubmitting.value = false;
    }
  }

  @override
  void onClose() {
    referralNoteController.dispose();
    super.onClose();
  }
}
