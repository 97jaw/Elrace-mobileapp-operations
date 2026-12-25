import 'package:el_race/ui/presentation/attendance_checkin/face/self_face_verify_result.dart';
import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';

/// Pure decisions for whether face verification runs (unit-tested).
abstract final class CheckinFaceFlow {
  static bool shouldVerify(CheckinContextModel? context) =>
      context?.faceRequired == true;

  static bool shouldWarmTemplate(CheckinContextModel? context) =>
      shouldVerify(context);

  /// Foreman on a low-end phone may skip face after the exemption API.
  static bool showLowEndProceed({
    required SelfFaceVerifyResult face,
    required bool allowed,
  }) =>
      !face.verified && face.isLowEndDevice && allowed;
}
