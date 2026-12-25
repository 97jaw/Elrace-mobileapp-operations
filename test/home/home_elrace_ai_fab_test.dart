import 'package:el_race/ui/presentation/home_screen/widgets/home_elrace_ai_fab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> _pumpFab(
  WidgetTester tester, {
  required Size screen,
  EdgeInsets padding = EdgeInsets.zero,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(
    bottom: padding.bottom,
    top: padding.top,
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);

  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(411.4, 843.4),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, __) => MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Stack(
              children: [
                Positioned(
                  right: HomeElraceAiFab.rightInset(),
                  bottom: HomeElraceAiFab.bottomInset(context),
                  child: const HomeElraceAiFab(),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('shows the helmet only and uses the productivity notice',
      (tester) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, __) => const MaterialApp(
          home: Scaffold(
            body: Center(child: HomeElraceAiFab()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, HomeElraceAiFab.size);
    expect(image.height, HomeElraceAiFab.size);
    expect(HomeElraceAiFab.size, greaterThan(108));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
      findsNothing,
    );

    await tester.tap(find.byType(HomeElraceAiFab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Elrace Ai features coming soon'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('keeps the same bottom-right inset on phone and tablet sizes',
      (tester) async {
    Future<Offset> fabOffset(Size screen, {double bottomPad = 0}) async {
      await _pumpFab(
        tester,
        screen: screen,
        padding: EdgeInsets.only(bottom: bottomPad),
      );
      final fab = tester.getRect(find.byType(HomeElraceAiFab));
      return Offset(screen.width - fab.right, screen.height - fab.bottom);
    }

    const phone = Size(390, 844);
    const smallPhone = Size(320, 568);
    const tablet = Size(768, 1024);

    final phoneOffset = await fabOffset(phone);
    final smallOffset = await fabOffset(smallPhone);
    final tabletOffset = await fabOffset(tablet);
    final paddedOffset = await fabOffset(phone, bottomPad: 34);

    expect(phoneOffset.dx, HomeElraceAiFab.edgeInset);
    expect(phoneOffset.dy, HomeElraceAiFab.bottomClearance);
    expect(smallOffset, phoneOffset);
    expect(tabletOffset, phoneOffset);
    expect(paddedOffset.dx, HomeElraceAiFab.edgeInset);
    expect(paddedOffset.dy, HomeElraceAiFab.bottomClearance + 34);
  });
}
