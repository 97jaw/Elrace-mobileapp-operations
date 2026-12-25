import 'package:el_race/core/site_management/face_recognition/profile_photo_face_db.dart';
import 'package:el_race/ui/presentation/attendance_checkin/face/checkin_face_flow.dart';
import 'package:el_race/ui/presentation/attendance_checkin/face/checkin_success_screen.dart';
import 'package:el_race/ui/presentation/attendance_checkin/face/self_face_template_service.dart';
import 'package:el_race/ui/presentation/attendance_checkin/face/self_face_verify_result.dart';
import 'package:el_race/ui/presentation/attendance_checkin/face/self_face_verify_screen.dart';
import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CheckinContextModel _ctx({bool face = false}) {
  return CheckinContextModel(
    mobileCheckinAllowed: true,
    biotimeOffices: const [],
    biotimeTerminals: const [],
    todayStatus: CheckinTodayStatus.empty,
    defaultRadiusM: 100,
    faceRequired: face,
  );
}

void main() {
  group('CheckinFaceFlow', () {
    test('shouldVerify follows face_required', () {
      expect(CheckinFaceFlow.shouldVerify(_ctx(face: false)), isFalse);
      expect(CheckinFaceFlow.shouldVerify(_ctx(face: true)), isTrue);
      expect(CheckinFaceFlow.shouldVerify(null), isFalse);
    });
  });

  group('SelfFaceTemplateService', () {
    test('templateDb is ProfilePhotoFaceDb.self, not instance', () {
      final db = SelfFaceTemplateService.instance.templateDb();
      expect(identical(db, ProfilePhotoFaceDb.self), isTrue);
      expect(identical(db, ProfilePhotoFaceDb.instance), isFalse);
    });

    test('timeoutMessage is a slow-phone message, not a photo message', () {
      expect(
        SelfFaceTemplateService.timeoutMessage.toLowerCase(),
        contains('taking too long'),
      );
      expect(
        SelfFaceTemplateService.timeoutMessage.toLowerCase(),
        isNot(contains('profile photo')),
      );
    });

    test('failureFor maps failed photo vs timeout', () {
      expect(
        SelfFaceTemplateService.failureFor(ProfileTemplateState.failed),
        SelfFaceFailure.noPhoto,
      );
      expect(
        SelfFaceTemplateService.failureFor(ProfileTemplateState.pending),
        SelfFaceFailure.timeout,
      );
      expect(
        SelfFaceTemplateService.failureFor(null),
        SelfFaceFailure.timeout,
      );
      expect(
        SelfFaceTemplateService.failureFor(ProfileTemplateState.ready),
        SelfFaceFailure.timeout,
      );
    });
  });

  group('SelfFaceVerifyScreen.shouldOfferEnroll', () {
    test('only when the profile photo is the problem', () {
      expect(
        SelfFaceVerifyScreen.shouldOfferEnroll(
          templateReady: false,
          mayEnroll: true,
          failure: SelfFaceFailure.noPhoto,
        ),
        isTrue,
      );
      expect(
        SelfFaceVerifyScreen.shouldOfferEnroll(
          templateReady: false,
          mayEnroll: true,
          failure: SelfFaceFailure.timeout,
        ),
        isFalse,
      );
      expect(
        SelfFaceVerifyScreen.shouldOfferEnroll(
          templateReady: false,
          mayEnroll: true,
          failure: SelfFaceFailure.device,
        ),
        isFalse,
      );
      expect(
        SelfFaceVerifyScreen.shouldOfferEnroll(
          templateReady: true,
          mayEnroll: true,
          failure: SelfFaceFailure.noPhoto,
        ),
        isFalse,
      );
    });
  });

  group('CheckinSuccessScreen Done', () {
    testWidgets('popToRoot returns to first route', (tester) async {
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(body: Text('home')),
        ),
      );
      navKey.currentState!.push(
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => CheckinSuccessScreen.popToRoot(ctx),
              child: const Text('done'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('done'), findsOneWidget);
      await tester.tap(find.text('done'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(find.text('done'), findsNothing);
    });
  });

  group('CheckinContextModel.face_required', () {
    test('parses face_required and profile_photo_url', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'face_required': true,
        'profile_photo_url': 'https://erp.elrace.com/public/user/image/1',
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(model.faceRequired, isTrue);
      expect(model.profilePhotoUrl, contains('public/user/image'));
      expect(model.hasFaceFallback, isFalse);
    });

    test('parses has_face_fallback', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'face_required': true,
        'has_face_fallback': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(model.hasFaceFallback, isTrue);
    });

    test('face_self_exempt_allowed true / missing false', () {
      final allowed = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'face_self_exempt_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(allowed.faceSelfExemptAllowed, isTrue);

      final missing = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(missing.faceSelfExemptAllowed, isFalse);
    });
  });

  group('SelfFaceVerifyResult.isLowEndDevice', () {
    test('deviceIssue set is low-end, failedMatch is not', () {
      const device = SelfFaceVerifyResult(
        verified: false,
        score: 0,
        livenessOk: false,
        deviceIssue: 'device',
      );
      expect(device.isLowEndDevice, isTrue);
      expect(SelfFaceVerifyResult.failedMatch.isLowEndDevice, isFalse);
    });
  });

  group('CheckinFaceFlow.showLowEndProceed', () {
    const device = SelfFaceVerifyResult(
      verified: false,
      score: 0,
      livenessOk: false,
      deviceIssue: 'device',
    );
    const timeout = SelfFaceVerifyResult(
      verified: false,
      score: 0,
      livenessOk: false,
      deviceIssue: 'timeout',
    );
    const noPhoto = SelfFaceVerifyResult(
      verified: false,
      score: 0,
      livenessOk: false,
      message: SelfFaceTemplateService.noPhotoMessage,
    );

    test('device or timeout + allowed shows proceed', () {
      expect(
        CheckinFaceFlow.showLowEndProceed(face: device, allowed: true),
        isTrue,
      );
      expect(
        CheckinFaceFlow.showLowEndProceed(face: timeout, allowed: true),
        isTrue,
      );
    });

    test('not allowed, noPhoto, or failedMatch stay hidden', () {
      expect(
        CheckinFaceFlow.showLowEndProceed(face: device, allowed: false),
        isFalse,
      );
      expect(
        CheckinFaceFlow.showLowEndProceed(face: noPhoto, allowed: true),
        isFalse,
      );
      expect(
        CheckinFaceFlow.showLowEndProceed(
          face: SelfFaceVerifyResult.failedMatch,
          allowed: true,
        ),
        isFalse,
      );
    });
  });
}
