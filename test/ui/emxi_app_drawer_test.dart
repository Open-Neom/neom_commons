import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neom_commons/ui/app_drawer.dart';
import 'package:neom_commons/ui/app_drawer_controller.dart';
import 'package:neom_core/app_config.dart';
import 'package:neom_core/domain/model/app_profile.dart';
import 'package:neom_core/domain/model/app_user.dart';
import 'package:neom_core/domain/model/user_subscription.dart';
import 'package:neom_core/domain/use_cases/user_service.dart';
import 'package:neom_core/utils/enums/app_in_use.dart';
import 'package:neom_core/utils/enums/subscription_level.dart';
import 'package:neom_core/utils/enums/subscription_status.dart';
import 'package:neom_core/utils/enums/user_role.dart';
import 'package:neom_core/utils/enums/verification_level.dart';
import 'package:sint/sint.dart';

class _FakeUserService implements UserService {
  @override
  AppUser user;

  @override
  AppProfile profile;

  @override
  UserSubscription? userSubscription;

  @override
  SubscriptionLevel subscriptionLevel;

  _FakeUserService({
    required this.user,
    required this.profile,
    this.userSubscription,
    this.subscriptionLevel = SubscriptionLevel.freemium,
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _TestTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'es_MX': {
          'inspiration': 'Inspiración',
          'learning': 'Aprender',
          'games': 'Juegos',
          'appItemQuotation': 'Cotiza tu libro',
          'crowdfunding': 'Fondeo Colectivo',
          'services': 'Servicios',
          'subscription': 'Suscripción',
          'releaseUpload': 'Posiciona tu libro',
          'wallet': 'Cartera',
          'dashboard': 'Dashboard',
          'digitalLibrary': 'Librería Digital',
          'settings': 'Configuración',
        },
      };
}

void main() {
  setUp(() {
    Sint.reset();
    AppConfig.instance.appInUse = AppInUse.e;
    AppConfig.instance.isGuestMode = false;
  });

  tearDown(() {
    Sint.reset();
  });

  Future<void> pumpDrawer(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      SintMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('es', 'MX'),
        home: const Scaffold(body: AppDrawer()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('EMXI drawer hides Posiciona tu libro without creator subscription and replaces Servicios with Suscripción', (tester) async {
    final userService = _FakeUserService(
      user: AppUser(id: 'u1', name: 'Lector', userRole: UserRole.subscriber),
      profile: AppProfile(id: 'p1', name: 'Lector', verificationLevel: VerificationLevel.none),
      userSubscription: UserSubscription(
        subscriptionId: 'sub_basic',
        level: SubscriptionLevel.basic,
        status: SubscriptionStatus.active,
      ),
      subscriptionLevel: SubscriptionLevel.basic,
    );
    Sint.put<UserService>(userService);

    await pumpDrawer(tester);

    expect(find.text('Inspiración'), findsOneWidget);
    expect(find.text('Aprender'), findsOneWidget);
    expect(find.text('Juegos'), findsOneWidget);
    expect(find.text('Cotiza tu libro'), findsOneWidget);
    expect(find.text('Fondeo Colectivo'), findsOneWidget);
    expect(find.text('Suscripción'), findsOneWidget);
    expect(find.text('Cartera'), findsOneWidget);

    // Removed or gated items:
    expect(find.text('Servicios'), findsNothing);
    expect(find.text('Librería Digital'), findsNothing);
    expect(find.text('Posiciona tu libro'), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
  });

  testWidgets('EMXI drawer shows Posiciona tu libro and Dashboard in exact order when creator subscription is active', (tester) async {
    final userService = _FakeUserService(
      user: AppUser(id: 'u2', name: 'Autor', userRole: UserRole.subscriber),
      profile: AppProfile(id: 'p2', name: 'Autor', verificationLevel: VerificationLevel.none),
      userSubscription: UserSubscription(
        subscriptionId: 'sub_creator',
        level: SubscriptionLevel.creator,
        status: SubscriptionStatus.active,
      ),
      subscriptionLevel: SubscriptionLevel.creator,
    );
    Sint.put<UserService>(userService);

    await pumpDrawer(tester);

    final orderedLabels = [
      'Inspiración',
      'Aprender',
      'Juegos',
      'Cotiza tu libro',
      'Fondeo Colectivo',
      'Suscripción',
      'Posiciona tu libro',
      'Cartera',
      'Dashboard',
    ];

    double previousY = -1;
    for (final label in orderedLabels) {
      final finder = find.text(label);
      expect(finder, findsOneWidget, reason: 'Expected drawer item "$label"');
      final y = tester.getTopLeft(finder).dy;
      expect(
        y,
        greaterThan(previousY),
        reason: '"$label" should appear below previous item',
      );
      previousY = y;
    }

    expect(find.text('Servicios'), findsNothing);
    expect(find.text('Librería Digital'), findsNothing);
  });

  test('hasRequiredReleaseSubscription gates by active creator+ tier', () {
    // 1. Expired creator subscription → false
    Sint.put<UserService>(_FakeUserService(
      user: AppUser(id: 'u3', userRole: UserRole.subscriber),
      profile: AppProfile(id: 'p3', verificationLevel: VerificationLevel.creator),
      userSubscription: UserSubscription(
        subscriptionId: 'sub_expired',
        level: SubscriptionLevel.creator,
        status: SubscriptionStatus.expired,
      ),
    ));
    final expiredCtrl = AppDrawerController()..onInit();
    expect(AppDrawer.hasRequiredReleaseSubscription(expiredCtrl), isFalse);

    // 2. Active plus (audiolecturas) subscription → false
    Sint.reset();
    Sint.put<UserService>(_FakeUserService(
      user: AppUser(id: 'u4', userRole: UserRole.subscriber),
      profile: AppProfile(id: 'p4', verificationLevel: VerificationLevel.none),
      userSubscription: UserSubscription(
        subscriptionId: 'sub_plus',
        level: SubscriptionLevel.plus,
        status: SubscriptionStatus.active,
      ),
    ));
    final plusCtrl = AppDrawerController()..onInit();
    expect(AppDrawer.hasRequiredReleaseSubscription(plusCtrl), isFalse);

    // 3. Active artist subscription → true
    Sint.reset();
    Sint.put<UserService>(_FakeUserService(
      user: AppUser(id: 'u5', userRole: UserRole.subscriber),
      profile: AppProfile(id: 'p5', verificationLevel: VerificationLevel.none),
      userSubscription: UserSubscription(
        subscriptionId: 'sub_artist',
        level: SubscriptionLevel.artist,
        status: SubscriptionStatus.active,
      ),
    ));
    final artistCtrl = AppDrawerController()..onInit();
    expect(AppDrawer.hasRequiredReleaseSubscription(artistCtrl), isTrue);

    // 4. Support role without subscription → true
    Sint.reset();
    Sint.put<UserService>(_FakeUserService(
      user: AppUser(id: 'u6', userRole: UserRole.support),
      profile: AppProfile(id: 'p6', verificationLevel: VerificationLevel.none),
    ));
    final supportCtrl = AppDrawerController()..onInit();
    expect(AppDrawer.hasRequiredReleaseSubscription(supportCtrl), isTrue);
  });
}
