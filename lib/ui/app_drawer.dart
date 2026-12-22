import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:neom_core/app_config.dart';
import 'package:neom_core/app_properties.dart';
import 'package:neom_core/domain/use_cases/login_service.dart';
import 'package:neom_core/domain/use_cases/release_upload_service.dart';
import 'package:neom_core/domain/use_cases/settings_service.dart';
import 'package:neom_core/domain/use_cases/user_service.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';
import 'package:neom_core/utils/core_utilities.dart';
import 'package:neom_core/utils/enums/app_in_use.dart';
import 'package:neom_core/utils/enums/itemlist_type.dart';
import 'package:neom_core/utils/enums/profile_type.dart';
import 'package:neom_core/utils/enums/subscription_level.dart';
import 'package:neom_core/utils/enums/subscription_status.dart';
import 'package:neom_core/utils/enums/user_role.dart';
import 'package:neom_core/utils/enums/verification_level.dart';
import 'package:sint/sint.dart';

import '../app_flavour.dart';
import '../utils/admineom_sso_launcher.dart';
import '../utils/app_alerts.dart';
import '../utils/auth_guard.dart';
import '../utils/constants/app_constants.dart';
import '../utils/constants/app_page_id_constants.dart';
import '../utils/constants/translations/app_translation_constants.dart';
import '../utils/constants/translations/common_translation_constants.dart';
import '../utils/enums/app_drawer_menu.dart';
import '../utils/text_utilities.dart';
import 'app_drawer_controller.dart';
import 'theme/app_color.dart';
import 'theme/app_theme.dart';
import 'widgets/custom_image.dart';
import 'widgets/custom_widgets.dart';


class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  /// True when the user holds an active creator-tier subscription
  /// (`SubscriptionLevel.creator` / Plan Posiciónate or higher), has support+
  /// staff role, or is a legacy verified creator without a lower/expired
  /// subscription record overriding it.
  static bool hasRequiredReleaseSubscription(AppDrawerController controller) {
    final userRole =
        controller.user?.userRole.value ?? UserRole.subscriber.value;
    if (userRole >= UserRole.support.value) return true;

    final userService = controller.userServiceImpl;
    final sub = userService?.userSubscription;
    if (sub != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final notExpired = sub.endDate <= 0 || sub.endDate > now;
      final isActiveStatus = sub.status == SubscriptionStatus.active ||
          sub.status == SubscriptionStatus.trial ||
          sub.isInGracePeriod;
      return notExpired &&
          isActiveStatus &&
          (sub.level?.value ?? SubscriptionLevel.freemium.value) >=
              SubscriptionLevel.creator.value;
    }

    final verificationLevel = userService?.profile.verificationLevel.value ??
        VerificationLevel.none.value;
    return verificationLevel >= VerificationLevel.creator.value;
  }

  @override
  Widget build(BuildContext context) {
    return SintBuilder<AppDrawerController>(
    id: AppPageIdConstants.appDrawer,
    init: AppDrawerController(),
    builder: (controller) {
      return Drawer(
        child: Container(
          decoration: AppTheme.appBoxDecoration,
          child: SafeArea(
            child: Stack(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    children: <Widget>[
                      AppTheme.heightSpace10,
                      _menuHeader(context, controller),
                      const Divider(),
                      // if(Sint.isRegistered<ProfileService>()) drawerRowOption(AppDrawerMenu.profile,  const Icon(Icons.person), context),
                      if (AppConfig.instance.appInUse == AppInUse.e) ...[
                        // Grupo 1: Inspiración · Aprender · Juegos
                        if (AppFlavour.showBlog())
                          drawerRowOption(AppDrawerMenu.inspiration, const FaIcon(FontAwesomeIcons.filePen), context),
                        if (AppFlavour.showLearning())
                          drawerRowOption(AppDrawerMenu.learning, const Icon(Icons.school), context),
                        if (AppFlavour.showGames())
                          drawerRowOption(AppDrawerMenu.games, const FaIcon(FontAwesomeIcons.gamepad), context),
                        const Divider(),
                        // Grupo 2: Cotiza tu libro · Fondeo colectivo
                        if (AppFlavour.showServices())
                          drawerRowOption(AppDrawerMenu.appItemQuotation, const Icon(Icons.calculate_outlined), context),
                        if (AppFlavour.showFounding())
                          drawerRowOption(AppDrawerMenu.crowdfunding, const Icon(Icons.rocket_launch_outlined), context),
                        const Divider(),
                        // Grupo 3: Suscripción · Posiciona tu libro · Cartera · Dashboard
                        drawerRowOption(
                          AppDrawerMenu.subscription,
                          const Icon(Icons.workspace_premium_outlined),
                          context,
                        ),
                        if (!AppConfig.instance.isGuestMode &&
                            AppFlavour.showReleaseUpload() &&
                            hasRequiredReleaseSubscription(controller))
                          drawerRowOption(
                            AppDrawerMenu.releaseUpload,
                            Icon(AppFlavour.getAppItemIcon()),
                            context,
                          ),
                        if (!AppConfig.instance.isGuestMode && AppFlavour.showWallet())
                          drawerRowOption(
                            AppDrawerMenu.wallet,
                            const Icon(Icons.account_balance_wallet_outlined),
                            context,
                          ),
                        if (!AppConfig.instance.isGuestMode &&
                            hasRequiredReleaseSubscription(controller))
                          drawerRowOption(
                            AppDrawerMenu.dashboard,
                            const Icon(Icons.analytics),
                            context,
                          ),
                        const Divider(),
                      ] else ...[
                        if(AppFlavour.showBooksLibrary())
                          drawerRowOption(AppDrawerMenu.digitalLibrary, const Icon(Icons.menu_book_outlined), context),
                        if(AppFlavour.showFounding())
                          drawerRowOption(AppDrawerMenu.crowdfunding, const Icon(Icons.rocket_launch_outlined), context),
                        if(AppFlavour.showGames())
                          drawerRowOption(AppDrawerMenu.games, const FaIcon(FontAwesomeIcons.gamepad), context),
                        if(AppFlavour.showBlog())
                          drawerRowOption(AppDrawerMenu.inspiration, const FaIcon(FontAwesomeIcons.filePen), context),
                        if(AppFlavour.showBands())
                          drawerRowOption(AppDrawerMenu.collectives, const Icon(Icons.people), context),
                        if(AppConfig.instance.appInUse == AppInUse.g && !AppConfig.instance.isGuestMode)
                          drawerRowOption(AppDrawerMenu.giglists, const Icon(Icons.queue_music_rounded), context),
                        if(AppFlavour.showVst())
                          drawerRowOption(AppDrawerMenu.vst, const FaIcon(FontAwesomeIcons.guitar), context),
                        if(AppFlavour.showDaw())
                          drawerRowOption(AppDrawerMenu.daw, const FaIcon(FontAwesomeIcons.sliders), context),
                        if(AppConfig.instance.appInUse == AppInUse.g)
                          drawerRowOption(AppDrawerMenu.gigMastering, const Icon(Icons.auto_awesome_rounded), context),
                        if(AppFlavour.showLearning())
                          drawerRowOption(AppDrawerMenu.learning, const Icon(Icons.school), context),
                        if(AppFlavour.showServices())
                          drawerRowOption(AppDrawerMenu.appItemQuotation, const Icon(Icons.calculate_outlined), context),
                        if(AppFlavour.isNeomApp()
                            && (controller.user?.userRole.value ?? UserRole.subscriber.value) >= UserRole.admin.value)
                          Column(
                            children: [
                              drawerRowOption(AppDrawerMenu.frequencies, Icon(AppFlavour.getInstrumentIcon()), context),
                              if(Sint.isRegistered<UserService>()) drawerRowOption(AppDrawerMenu.presets, const Icon(Icons.surround_sound_outlined), context),
                            ],
                          ),
                        if(!AppFlavour.isNeomApp()) //TODO Not implemented on "C" app yet
                          drawerRowOption(AppDrawerMenu.requests, const Icon(Icons.email), context),
                        Column(
                          children: [
                            const Divider(),
                            if(AppFlavour.showServices())
                              Column(
                                children: [
                                  drawerRowOption(AppDrawerMenu.services, const Icon(Icons.room_service), context),
                                  const Divider(),
                                ],
                              ),
                            if(AppFlavour.showWallet() && !AppConfig.instance.isGuestMode)
                              drawerRowOption(AppDrawerMenu.wallet, const Icon(Icons.account_balance_wallet_outlined), context),
                            if(AppConfig.instance.appInUse == AppInUse.g && !AppConfig.instance.isGuestMode
                                && (controller.appProfile.value?.type == ProfileType.appArtist
                                    || (controller.userServiceImpl?.profile.verificationLevel.value ?? 0) >= VerificationLevel.creator.value
                                    || (controller.user?.userRole.value ?? 0) >= UserRole.support.value))
                              Column(
                                children: [
                                  if(AppFlavour.showReleaseUpload())
                                    drawerRowOption(AppDrawerMenu.releaseUpload, Icon(AppFlavour.getAppItemIcon()), context),
                                  drawerRowOption(AppDrawerMenu.casete, const Icon(Icons.analytics_outlined), context),
                                  const Divider(),
                                ],
                              )
                            else if(((controller.userServiceImpl?.profile.verificationLevel.value
                                ?? VerificationLevel.none.value) >= VerificationLevel.creator.value
                                || (controller.user?.userRole.value ?? UserRole.subscriber.value) >= UserRole.support.value)
                            ) Column(
                              children: [
                                if(AppFlavour.showReleaseUpload())
                                  drawerRowOption(AppDrawerMenu.releaseUpload, Icon(AppFlavour.getAppItemIcon()), context),
                                drawerRowOption(AppDrawerMenu.dashboard, const Icon(Icons.analytics), context),
                                const Divider(),
                              ],
                            ),
                          ],
                        ),
                      ],
                      ///DEPRECATED - Moved to shopHub in neom_shop
                      // if(AppFlavour.showWallet() && ((controller.userServiceImpl?.profile.verificationLevel.value
                      //     ?? VerificationLevel.none.value) >= VerificationLevel.creator.value
                      //     || (controller.user?.userRole.value ?? UserRole.subscriber.value) >= UserRole.support.value)
                      // ) Column(
                      //   children: [
                      //     drawerRowOption(AppDrawerMenu.wallet, const FaIcon(FontAwesomeIcons.coins), context),
                      //     const Divider(),
                      //   ],
                      // ),
                      if (!AppConfig.instance.isGuestMode &&
                          (AppConfig.instance.appInUse == AppInUse.e ||
                              AppConfig.instance.appInUse == AppInUse.c) &&
                          (controller.user?.userRole.value ??
                                  UserRole.subscriber.value) >
                              UserRole.subscriber.value)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.science_outlined,
                                    size: 15,
                                    color: Colors.amberAccent,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Experimental',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                      color: Colors.amberAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (AppConfig.instance.appInUse == AppInUse.e)
                              ListTile(
                                onTap: () {
                                  Scaffold.maybeOf(context)?.closeDrawer();
                                  Sint.toNamed('/publisher');
                                },
                                leading: const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Icon(Icons.auto_stories_outlined),
                                ),
                                title: customText(
                                  'Neom DesignCraft',
                                  textAlign: TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 20,
                                    color: AppColor.lightGrey,
                                  ),
                                  context: context,
                                ),
                              ),
                            if (AppConfig.instance.appInUse == AppInUse.c) ...[
                              ListTile(
                                onTap: () {
                                  Scaffold.maybeOf(context)?.closeDrawer();
                                  Sint.toNamed('/sanctuary');
                                },
                                leading: const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Icon(Icons.podcasts_outlined),
                                ),
                                title: customText(
                                  'cyberTabSanctuary'.tr,
                                  textAlign: TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 20,
                                    color: AppColor.lightGrey,
                                  ),
                                  context: context,
                                ),
                              ),
                              ListTile(
                                onTap: () {
                                  Scaffold.maybeOf(context)?.closeDrawer();
                                  Sint.toNamed(AppRouteConstants.audioPlayer);
                                },
                                leading: const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Icon(Icons.headphones_outlined),
                                ),
                                title: customText(
                                  'Audio',
                                  textAlign: TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 20,
                                    color: AppColor.lightGrey,
                                  ),
                                  context: context,
                                ),
                              ),
                              ListTile(
                                onTap: () {
                                  Scaffold.maybeOf(context)?.closeDrawer();
                                  Sint.toNamed(AppRouteConstants.liveDiscover);
                                },
                                leading: const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Icon(Icons.record_voice_over_outlined),
                                ),
                                title: customText(
                                  'Salas en Vivo',
                                  textAlign: TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 20,
                                    color: AppColor.lightGrey,
                                  ),
                                  context: context,
                                ),
                              ),
                            ],
                            const Divider(),
                          ],
                        ),
                      if(AppConfig.instance.appInUse == AppInUse.g && !AppConfig.instance.isGuestMode)
                        Column(
                          children: [
                            const Divider(),
                            Theme(
                              data: Theme.of(context).copyWith(
                                dividerColor: Colors.transparent,
                              ),
                              child: ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                                childrenPadding: const EdgeInsets.only(left: 12),
                                iconColor: Colors.white70,
                                collapsedIconColor: Colors.white54,
                                leading: const Icon(Icons.storefront_outlined, color: Colors.white70),
                                title: customText(
                                  'business'.tr,
                                  textAlign: TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: AppColor.lightGrey,
                                  ),
                                  context: context,
                                ),
                                children: [
                                  ((controller.user?.hasApprovedRehearsalRoom ?? false)
                                      || (controller.appProfile.value?.hasApprovedRehearsalRoom ?? false)
                                      || controller.appProfile.value?.type == ProfileType.facilitator)
                                    ? drawerRowOption(AppDrawerMenu.rehearsalHost, const Icon(Icons.meeting_room_outlined), context)
                                    : drawerRowOption(AppDrawerMenu.registerRehearsalRoom, const Icon(Icons.add_business_outlined), context),
                                  if((controller.user?.hasApprovedRehearsalRoom ?? false)
                                      || (controller.appProfile.value?.hasApprovedRehearsalRoom ?? false)
                                      || controller.appProfile.value?.type == ProfileType.host
                                      || controller.appProfile.value?.type == ProfileType.facilitator)
                                    drawerRowOption(AppDrawerMenu.pos, const Icon(Icons.qr_code_scanner), context),
                                ],
                              ),
                            ),
                          ],
                        ),
                      if(AdmineomSsoLauncher.canAccess(minimumRole: UserRole.support))
                        Column(
                          children: [
                            if (AppConfig.instance.appInUse != AppInUse.e)
                              const Divider(),
                            ListTile(
                              onTap: () {
                                Scaffold.maybeOf(context)?.closeDrawer();
                                AdmineomSsoLauncher.open(
                                  minimumRole: UserRole.support,
                                );
                              },
                              leading: const Padding(
                                padding: EdgeInsets.only(top: 5),
                                child: Icon(Icons.admin_panel_settings_outlined),
                              ),
                              title: customText(
                                'Admineom',
                                textAlign: TextAlign.start,
                                style: TextStyle(
                                  fontSize: 20,
                                  color: AppColor.lightGrey,
                                ),
                                context: context,
                              ),
                              trailing: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                                color: Colors.white54,
                              ),
                            ),
                            if (AppConfig.instance.appInUse == AppInUse.e)
                              const Divider(),
                          ],
                        ),
                      if(Sint.isRegistered<SettingsService>()) drawerRowOption(AppDrawerMenu.settings, const Icon(Icons.settings), context),
                      if(Sint.isRegistered<LoginService>() && !AppConfig.instance.isGuestMode) Column(
                        children: [
                          const Divider(),
                          drawerRowOption(AppDrawerMenu.logout, const Icon(Icons.logout), context),
                      ],)

                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _menuHeader(BuildContext context, AppDrawerController controller) {

    if(controller.user?.id.isNotEmpty ?? false) {
      return Center(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if(controller.appProfile.value != null) GestureDetector(
              child: Container(
                height: 56,
                width: 56,
                margin: const EdgeInsets.only(left: 20, top: 15),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(28),
                  image: DecorationImage(
                    image: platformImageProvider(controller.appProfile.value!.photoUrl.isNotEmpty
                            ? controller.appProfile.value!.photoUrl : AppProperties.getAppLogoUrl()),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              onTap: ()=> Sint.toNamed(AppRouteConstants.profile),
            ),
            ListTile(
              onTap: () {
                Sint.toNamed(AppRouteConstants.profile);
              },
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if(controller.appProfile.value != null) Text(TextUtilities.capitalizeFirstLetter(controller.appProfile.value!.name.length > AppConstants.maxDrawerNameLength
                          ? "${controller.appProfile.value!.name.substring(0,AppConstants.maxDrawerNameLength)}..." : controller.appProfile.value!.name,),
                        style: AppTheme.primaryTitleText,
                        overflow: TextOverflow.fade,
                      ),
                      if(controller.userServiceImpl != null && controller.user != null && controller.user!.userRole != UserRole.subscriber) IconButton(
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.keyboard_arrow_down_outlined),
                          onPressed: ()=> controller.isButtonDisabled.value ? {} : AppAlerts.selectProfileModal(context: context,
                              profiles: controller.user!.profiles, currentProfileId: controller.appProfile.value?.id ?? '',
                              onChangeProfile: controller.userServiceImpl!.changeProfile,
                              onCreateProfile: controller.userServiceImpl!.createProfile
                          )
                      )
                    ],
                  ),
                  if(controller.userServiceImpl != null && controller.userServiceImpl!.user.userRole != UserRole.subscriber)
                    Text(controller.userServiceImpl!.user.userRole.name.tr, style: const TextStyle(fontSize: 14)),
                ],
              ),
              subtitle: AppConfig.instance.appInUse != AppInUse.c ? buildVerifyProfile(controller,context) : null,
            ),
          ],
        ),
      );
    } else {
      bool isLoginEnable = Sint.isRegistered<LoginService>();
      return customInkWell(
        context: context,
        onPressed: () {
          if (isLoginEnable) {
            final safeReturn = AuthGuard.sanitizeRedirectRoute(Sint.currentRoute);
            final shouldReturn = safeReturn != null &&
                safeReturn != AppRouteConstants.root &&
                safeReturn != AppRouteConstants.home;
            if (shouldReturn) {
              AuthGuard.pendingRedirectRoute = safeReturn;
              AuthGuard.pendingRedirectArgs = Sint.arguments;
            }
            AppConfig.instance.isGuestMode = false;
            Sint.offAllNamed(
              AppRouteConstants.login,
              arguments: shouldReturn
                  ? {'nextRoute': safeReturn, 'nextArgs': Sint.arguments}
                  : null,
            );
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 200, minHeight: 100),
          child: Center(
            child: Text(
              isLoginEnable ?
              CommonTranslationConstants.loginToContinue.tr :
              CommonTranslationConstants.integrateLoginModule.tr,
              style: AppTheme.primaryTitleText,
            ),
          ),
        ),
      );
    }
  }

  Widget buildVerifyProfile(AppDrawerController controller, BuildContext context) {
    List<Widget> widgets = [];

    if(controller.appProfile.value != null && controller.appProfile.value?.verificationLevel != VerificationLevel.none) {
      widgets.add(customText(CoreUtilities.getProfileMainFeature(controller.appProfile.value!).tr.capitalize,
          style: AppTheme.primarySubtitleText.copyWith(
              color: Colors.white70, fontSize: 15),
          context: context));
      widgets.add(AppTheme.widthSpace5);
      widgets.add(AppFlavour.getVerificationIcon(controller.appProfile.value!.verificationLevel));
    } else if(controller.user?.subscriptionId.isEmpty ?? true) {
      if(controller.appProfile.value?.type == ProfileType.general) {
        widgets.add(TextButton(
          onPressed: () => AppAlerts.getSubscriptionAlert(controller.subscriptionServiceImpl, context, AppRouteConstants.home),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero, // Remove padding here
            textStyle: const TextStyle(decoration: TextDecoration.underline), // Keep your underline style
          ),
          child: Text(CommonTranslationConstants.acquireSubscription.tr,),
        ));
      } else if(controller.appProfile.value != null) {
        widgets.add(customText(CoreUtilities.getProfileMainFeature(controller.appProfile.value!).tr.capitalize,
            style: AppTheme.primarySubtitleText.copyWith(
                color: Colors.white70, fontSize: 15),
            context: context));
        widgets.add(AppTheme.widthSpace5);
        widgets.add(const Icon(Icons.verified_outlined, color: Colors.white70));
        widgets.add(TextButton(
            onPressed: () => AppAlerts.getSubscriptionAlert(controller.subscriptionServiceImpl, context, AppRouteConstants.home),
            child: Text(CommonTranslationConstants.verifyProfile.tr,
              style: const TextStyle(decoration: TextDecoration.underline),
            )
        ));
      }
    } else {
      if(controller.user?.subscriptionId == SubscriptionLevel.basic.name) {
        widgets.add(Text(CommonTranslationConstants.enjoyTheApp.tr,));
      } else {
        widgets.add(Text(CommonTranslationConstants.activeSubscription.tr,));
      }

    }


    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: widgets,
    );
  }

  ListTile drawerRowOption(AppDrawerMenu selectedMenu, Icon icon, BuildContext context, {bool isEnabled = true}) {
    return ListTile(
      onTap: () {
        if(isEnabled) {
          switch(selectedMenu) {
            case AppDrawerMenu.profile:
              Sint.toNamed(AppRouteConstants.profile);
              break;
            case AppDrawerMenu.instruments:
              Sint.toNamed(AppRouteConstants.instrumentsFav);
              break;
            case AppDrawerMenu.genres:
              if (isEnabled) Sint.toNamed(AppRouteConstants.genresFav);
              break;
            case AppDrawerMenu.collectives:
              Sint.toNamed(AppRouteConstants.collectives);
              break;
            case AppDrawerMenu.events:
              Sint.toNamed(AppRouteConstants.events);
              break;
            case AppDrawerMenu.inbox:
              Sint.toNamed(AppRouteConstants.inbox);
              break;
            case AppDrawerMenu.calendar:
              Sint.toNamed(AppRouteConstants.calendar);
              break;
            case AppDrawerMenu.services:
              Sint.toNamed(AppRouteConstants.services);
              break;
            case AppDrawerMenu.subscription:
              AuthGuard.protect(
                context,
                () => Sint.toNamed(AppRouteConstants.subscriptionPlans),
                redirectRoute: AppRouteConstants.subscriptionPlans,
              );
              break;
            case AppDrawerMenu.requests:
              Sint.toNamed(AppRouteConstants.request);
              break;
            case AppDrawerMenu.booking:
              Sint.toNamed(AppRouteConstants.booking);
              break;
            case AppDrawerMenu.directory:
              AuthGuard.protect(
                context,
                () => Sint.toNamed(AppRouteConstants.directory),
                redirectRoute: AppRouteConstants.directory,
              );
              break;
            case AppDrawerMenu.wallet:
              Sint.toNamed(AppRouteConstants.wallet);
              break;
            case AppDrawerMenu.giglists:
              Sint.toNamed(AppRouteConstants.lists, arguments: [ItemlistType.giglist]);
              break;
            case AppDrawerMenu.mates:
              Sint.toNamed(AppRouteConstants.mates);
              break;
            case AppDrawerMenu.rehearsalHost:
              Sint.toNamed('/booking/host');
              break;
            case AppDrawerMenu.registerRehearsalRoom:
              Sint.toNamed('/booking/register-room');
              break;
            case AppDrawerMenu.pos:
              if (AppConfig.instance.appInUse == AppInUse.g) {
                final user = Sint.isRegistered<UserService>()
                    ? Sint.find<UserService>()
                    : null;
                final isRoomHost = (user?.user.hasApprovedRehearsalRoom ?? false) ||
                    (user?.profile.hasApprovedRehearsalRoom ?? false) ||
                    user?.profile.type == ProfileType.host ||
                    user?.profile.type == ProfileType.facilitator;
                if (isRoomHost) {
                  Sint.toNamed(AppRouteConstants.bookingScanner);
                  break;
                }
              }
              AdmineomSsoLauncher.open(
                targetPath: '/pos',
                minimumRole: UserRole.pos,
              );
              break;
            case AppDrawerMenu.settings:
              Sint.toNamed(AppRouteConstants.settingsPrivacy);
              break;
            case AppDrawerMenu.crowdfunding:
              Sint.toNamed(AppRouteConstants.foundingHome);
              break;
            case AppDrawerMenu.appItemQuotation:
              Sint.toNamed(AppRouteConstants.quotation);
              break;
            case AppDrawerMenu.logout:
              Sint.toNamed(AppRouteConstants.logout,
                  arguments: [AppRouteConstants.logout]
              );
              break;
            case AppDrawerMenu.releaseUpload:
              if (kIsWeb && Sint.isRegistered<ReleaseUploadService>()) {
                Scaffold.maybeOf(context)?.closeDrawer();
                Sint.find<ReleaseUploadService>().showUploadModal(context);
              } else {
                Sint.toNamed(AppRouteConstants.releaseUpload);
              }
              break;
            case AppDrawerMenu.digitalLibrary:
              Sint.toNamed(AppRouteConstants.libraryHome);
              break;
            case AppDrawerMenu.frequencies:
              Sint.toNamed(AppRouteConstants.frequencyFav);
              break;
            case AppDrawerMenu.presets:
              Sint.toNamed(AppRouteConstants.chamber);
              break;
            case AppDrawerMenu.inspiration:
              Sint.toNamed(AppRouteConstants.blog);
              break;
            case AppDrawerMenu.nupale:
              Sint.toNamed(AppRouteConstants.nupaleHome);
              break;
            case AppDrawerMenu.casete:
              Sint.toNamed(AppRouteConstants.caseteHome);
              break;
            case AppDrawerMenu.games:
              Sint.toNamed(AppRouteConstants.games);
              break;
            case AppDrawerMenu.learning:
              Sint.toNamed(AppRouteConstants.learning);
              break;
            case AppDrawerMenu.vst:
              Sint.toNamed(AppRouteConstants.vstHome);
              break;
            case AppDrawerMenu.daw:
              Sint.toNamed(AppRouteConstants.dawProjects);
              break;
            case AppDrawerMenu.gigMastering:
              Sint.toNamed(AppRouteConstants.mastering);
              break;
            case AppDrawerMenu.erp:
              AdmineomSsoLauncher.open(
                targetPath: AppRouteConstants.erp,
                minimumRole: UserRole.erp,
              );
              break;
            case AppDrawerMenu.kanban:
              AdmineomSsoLauncher.open(
                targetPath: AppRouteConstants.kanbanDashboard,
                minimumRole: UserRole.support,
              );
              break;
            case AppDrawerMenu.dashboard:
              Sint.toNamed(AppConfig.instance.appInUse == AppInUse.g
                  ? AppRouteConstants.caseteHome
                  : AppRouteConstants.shopHub);
              break;
          }
        }
      },
      leading: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: icon
      ),
      title: customText(
        selectedMenu == AppDrawerMenu.collectives
            ? AppTranslationConstants.collectives.tr
            : selectedMenu == AppDrawerMenu.subscription
                ? AppTranslationConstants.subscription.tr
                : selectedMenu == AppDrawerMenu.dashboard
                    ? TextUtilities.capitalizeFirstLetter(
                        AppTranslationConstants.dashboard.tr,
                      )
                    : selectedMenu.name.tr,
        textAlign: TextAlign.start,
        style: TextStyle(
          fontSize: 20,
          color: isEnabled ? AppColor.lightGrey : AppColor.secondary,
        ), context: context,
      ),
    );
  }

}
