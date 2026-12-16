// ignore_for_file: prefer_interpolation_to_compose_strings

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/features/service_feature.dart';
import '../core/features/service_features_provider.dart';
import '../core/sync/sync_conflict_page.dart';
import '../core/sync/sync_center_page.dart';
import '../core/sync/sync_tours.dart';
import '../core/tour/tour.dart';
import '../features/attendance/presentation/attendance_session_page.dart';
import '../features/attendance/presentation/tours/attendance_tours.dart';
import '../features/attendance/presentation/attendance_class_picker_page.dart';
import '../features/attendance/presentation/meeting_list_page.dart';
import '../features/attendance/presentation/meeting_schedules_page.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/auth/presentation/session_gate.dart';
import '../features/auth/presentation/tours/auth_admin_tours.dart';
import '../features/export/presentation/export_page.dart';
import '../features/follow_up/presentation/follow_up_hub_page.dart';
import '../features/help/help_page.dart';
import '../features/help/tours/help_tour.dart';
import '../features/reports/presentation/reports_page.dart';
import '../features/weekly_prep/presentation/weekly_prep_page.dart';
import '../features/spiritual_notebook/presentation/spiritual_notebook_page.dart';
import '../features/servants/presentation/servant_management_page.dart';
import '../features/service/presentation/service_dashboard_page.dart';
import '../features/service/presentation/stage_dashboard_page.dart';
import '../features/service/presentation/structure_settings_page.dart';
import '../features/service/presentation/system_settings_page.dart';
import '../features/auth/presentation/system_admin_home_page.dart';
import '../features/auth/presentation/servant_sign_up_page.dart';
import '../features/auth/presentation/servant_registration_requests_page.dart';
import '../features/auth/presentation/password_recovery_pages.dart';
import '../features/service/presentation/service_settings_page.dart';
import '../features/service/presentation/service_branding_page.dart';
import '../features/service/service.dart';
import '../features/points_store/points_store.dart';
import '../features/settings/presentation/global_settings_page.dart';
import '../features/settings/presentation/settings_providers.dart';
import '../features/students/presentation/students_page.dart';
import '../features/students/students.dart';
import 'app_shell.dart';
import 'design/service_theme_scope.dart';
import 'theme.dart';

class ChurchServiceApp extends ConsumerStatefulWidget {
  const ChurchServiceApp({super.key});
  @override
  ConsumerState<ChurchServiceApp> createState() => _ChurchServiceAppState();
}

class _ChurchServiceAppState extends ConsumerState<ChurchServiceApp> {
  late final GoRouter _router;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _router = _createRouter();
    _lifecycleListener = AppLifecycleListener(onResume: _refreshActiveServiceFeatures);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final textScaler = ref.watch(textScalerProvider);
    final profileState = ref.watch(currentServantProfileProvider);
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final tourRole = profileState.hasValue
        ? (profileState.value?.role ?? (isSuperAdmin ? 'super_admin' : 'authenticated'))
        : 'authenticated';
    ref.listen(authUserProvider, (previous, next) => _router.refresh());
    return MaterialApp.router(
      title: 'أسرة تلاميذ المسيح',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppDarkTheme(),
      themeMode: themeMode,
      routerConfig: _router,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: textScaler),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: TourRoleScope(
              role: tourRole,
              child: TourRuntimeScope(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
      },
    );
  }

  void _refreshActiveServiceFeatures() {
    final path = _router.routeInformationProvider.value.uri.path;
    final match = RegExp(r'^/service/([^/]+)').firstMatch(path);
    if (match != null) {
      ref.invalidate(serviceFeaturesProvider(match.group(1)!));
    }
  }

  GoRouter _createRouter() => GoRouter(
    initialLocation: '/login',
    redirect: (context, state) async {
      const publicPaths = {
        '/login',
        '/signup',
        '/forgot-password',
        '/reset-password',
        '/auth/callback',
      };
      final isAuthenticated =
          ref.read(authRepositoryProvider).currentUser != null;
      final path = state.uri.path;
      if (!isAuthenticated && !publicPaths.contains(path)) return '/login';
      if (isAuthenticated && path == '/login') return '/session';

      // Central guard for every service-scoped module route. Navigation
      // filtering is supplementary; direct URLs are checked here as well.
      if (isAuthenticated) {
        final serviceMatch =
            RegExp(r'^/service/([^/]+)(?:/(.*))?$').firstMatch(path);
        if (serviceMatch != null) {
          final serviceId = serviceMatch.group(1)!;
          final registry = ref.read(serviceFeatureRegistryProvider);
          ServiceFeatureSnapshot flags;
          try {
            flags = await ref.read(serviceFeaturesProvider(serviceId).future);
          } catch (_) {
            flags = ServiceFeatureSnapshot.offlineDefaults(registry);
          }
          final disabledRedirect =
              serviceFeatureRedirectForPath(path, registry, flags);
          if (disabledRedirect != null) return disabledRedirect;
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/app', redirect: (context, state) => '/session'),
      GoRoute(
        path: '/help',
        builder: (context, state) => TourScreenHost(
          tour: helpTour,
          mode: TourLaunchMode.prompt,
          child: HelpPage(
            initialFaqId: state.uri.queryParameters['faqId'],
            initialCategory: state.uri.queryParameters['category'],
          ),
        ),
      ),
      GoRoute(
        path: '/help/:faqId',
        builder: (context, state) => TourScreenHost(
          tour: helpTour,
          mode: TourLaunchMode.prompt,
          child: HelpPage(initialFaqId: state.pathParameters['faqId']),
        ),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => TourScreenHost(
          tour: systemAdminHomeTour,
          role: 'super_admin',
          mode: TourLaunchMode.prompt,
          child: const SystemAdminHomePage(),
        ),
      ),
      GoRoute(
        path: '/admin/servant-registrations',
        builder: (context, state) => TourScreenHost(
          tour: servantRegistrationRequestsTour,
          role: 'super_admin',
          mode: TourLaunchMode.prompt,
          child: const ServantRegistrationRequestsPage(),
        ),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: '/auth/callback',
        builder: (context, state) => const AuthCallbackPage(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const ServantSignUpPage(),
      ),
      GoRoute(
        path: '/session',
        builder: (context, state) => const TourScreenHost(
          tour: sessionGateTour,
          mode: TourLaunchMode.prompt,
          child: SessionGate(),
        ),
      ),
      GoRoute(
        path: '/sync/conflicts',
        builder: (context, state) => const TourScreenHost(
          tour: syncConflictTour,
          mode: TourLaunchMode.prompt,
          child: SyncConflictPage(),
        ),
      ),
      GoRoute(
        path: '/sync',
        builder: (context, state) => const TourScreenHost(
          tour: syncCenterTour,
          mode: TourLaunchMode.prompt,
          child: SyncCenterPage(),
        ),
      ),
      GoRoute(
        path: '/service/:serviceId',
        redirect: (context, state) {
          final servicePath = '/service/${state.pathParameters['serviceId']}';
          return state.uri.path == servicePath
              ? '$servicePath/dashboard'
              : null;
        },
        routes: [
          ShellRoute(
            builder: (context, state, child) => ProviderScope(
              overrides: [
                studentPointsCardsExportCallbackProvider.overrideWithValue((
                  {
                    required BuildContext context,
                    required String serviceId,
                    String? classId,
                    String? className,
                    List<String>? studentIds,
                    required bool singleStudent,
                  }
                ) async {
                  var serviceName = 'خدمة التربية الكنسية';
                  try {
                    final service = await ref
                        .read(serviceRepositoryProvider)
                        .getService(serviceId);
                    serviceName = service?.name ?? serviceName;
                  } catch (_) {
                    // The export dialog still displays the online-only state.
                  }
                  if (!context.mounted) return;
                  await showPointsCardsExportDialog(
                    context,
                    serviceId: serviceId,
                    serviceName: serviceName,
                    classId: classId,
                    className: className,
                    studentIds: studentIds,
                    singleStudent: singleStudent,
                  );
                }),
              ],
              child: ServiceThemeScope(
                child: AppShell(
                  serviceId: state.pathParameters['serviceId']!,
                  child: child,
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'help',
                builder: (context, state) => HelpPage(
                  serviceId: state.pathParameters['serviceId']!,
                  initialFaqId: state.uri.queryParameters['faqId'],
                  initialCategory: state.uri.queryParameters['category'],
                ),
                routes: [
                  GoRoute(
                    path: ':faqId',
                    builder: (context, state) => HelpPage(
                      serviceId: state.pathParameters['serviceId']!,
                      initialFaqId: state.pathParameters['faqId'],
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'dashboard',
                builder: (context, state) => ServiceDashboardPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'stage/:stageId',
                builder: (context, state) => StageDashboardPage(
                  serviceId: state.pathParameters['serviceId']!,
                  stageId: state.pathParameters['stageId']!,
                ),
                routes: [
                  GoRoute(
                    path: 'class/:classId',
                    builder: (context, state) => ClassDashboardPage(
                      serviceId: state.pathParameters['serviceId']!,
                      stageId: state.pathParameters['stageId']!,
                      classId: state.pathParameters['classId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'students',
                builder: (context, state) =>
                    StudentsPage(serviceId: state.pathParameters['serviceId']!),
              ),
              GoRoute(
                path: 'attendance',
                builder: (context, state) => MeetingListPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/meetings',
                builder: (context, state) => MeetingSchedulesPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'attendance/class-picker/:meetingId',
                builder: (context, state) => AttendanceClassPickerPage(
                  serviceId: state.pathParameters['serviceId']!,
                  meetingId: state.pathParameters['meetingId']!,
                ),
              ),
              GoRoute(
                path: 'follow-up',
                builder: (context, state) => FollowUpHubPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'reports',
                builder: (context, state) =>
                    ReportsPage(serviceId: state.pathParameters['serviceId']!),
              ),
              GoRoute(
                path: 'prep',
                builder: (context, state) => WeeklyPrepPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'spiritual-notebook',
                builder: (context, state) => SpiritualNotebookPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
                routes: [
                  GoRoute(
                    path: 'student/:membershipId',
                    builder: (context, state) {
                      final extra = state.extra;
                      final navigation = extra is Map<String, dynamic>
                          ? extra
                          : const <String, dynamic>{};
                      return SpiritualNotebookStudentPage(
                        serviceId: state.pathParameters['serviceId']!,
                        membershipId: state.pathParameters['membershipId']!,
                        studentIds:
                            (navigation['studentIds'] as List<dynamic>? ?? const [])
                                .whereType<String>()
                                .toList(),
                        studentIndex:
                            navigation['studentIndex'] as int? ?? 0,
                        weekStart: navigation['weekStart'] as String?,
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                path: 'servants',
                builder: (context, state) => ServantManagementPage(
                  serviceId: state.pathParameters['serviceId']!,
                  openAddOnLoad: state.uri.queryParameters['add'] == 'true',
                ),
              ),
              GoRoute(
                path: 'export',
                builder: (context, state) => ExportPage(
                  serviceId: state.pathParameters['serviceId']!,
                  classId: state.uri.queryParameters['classId'],
                ),
              ),
              GoRoute(
                path: 'graduation',
                builder: (context, state) => ExportPage(
                  serviceId: state.pathParameters['serviceId']!,
                  graduationOnly: true,
                ),
              ),
              GoRoute(
                path: 'my-settings',
                builder: (context, state) => GlobalSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings',
                builder: (context, state) => ServiceSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/branding',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      serviceBrandingAccessProvider(serviceId).future,
                    );
                    return serviceBrandingRedirectTarget(
                      serviceId,
                      allowed,
                    );
                  } catch (_) {
                    return serviceBrandingRedirectTarget(serviceId, false);
                  }
                },
                builder: (context, state) => ServiceBrandingPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/points-store/operators',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreOperatorsAccessProvider(serviceId).future,
                    );
                    return pointsStoreOperatorsRedirectTarget(
                      serviceId,
                      allowed,
                    );
                  } catch (_) {
                    return pointsStoreOperatorsRedirectTarget(serviceId, false);
                  }
                },
                builder: (context, state) => PointsStoreOperatorsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/analytics',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreAnalyticsAccessProvider(serviceId).future,
                    );
                    return pointsStoreAnalyticsRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStoreAnalyticsRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsAnalyticsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/season-reset',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsSeasonResetAccessProvider(serviceId).future,
                    );
                    return pointsSeasonResetRedirectTarget(allowed);
                  } catch (_) {
                    return pointsSeasonResetRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsSeasonResetPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/cards',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreAnalyticsAccessProvider(serviceId).future,
                    );
                    return pointsStoreAnalyticsRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStoreAnalyticsRedirectTarget(false);
                  }
                },
                builder: (context, state) {
                  final serviceId = state.pathParameters['serviceId']!;
                  return PointsCardsPage(
                    serviceId: serviceId,
                    loadServiceName: () async {
                      final service = await ref
                          .read(serviceRepositoryProvider)
                          .getService(serviceId);
                      return service?.name ?? 'خدمة التربية الكنسية';
                    },
                    loadClasses: () async {
                      final repository = ref.read(serviceRepositoryProvider);
                      final stages = await repository.getStages(serviceId);
                      final classes = <PointsCardsClass>[];
                      for (final stage in stages) {
                        for (final item in await repository.getClasses(stage.id)) {
                          classes.add(PointsCardsClass(
                            id: item.id,
                            name: '${stage.name} • ${item.name}',
                          ));
                        }
                      }
                      classes.sort((a, b) => a.name.compareTo(b.name));
                      return classes;
                    },
                  );
                },
              ),
              GoRoute(
                path: 'points-store/pos',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStorePosAccessProvider(serviceId).future,
                    );
                    return pointsStorePosRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStorePosRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsStorePosPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/structure',
                builder: (context, state) => StructureSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/system',
                builder: (context, state) => SystemSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'attendance/session/:meetingId/:classId',
                builder: (context, state) => AttendanceSessionPage(
                  serviceId: state.pathParameters['serviceId']!,
                  meetingId: state.pathParameters['meetingId']!,
                  classId: state.pathParameters['classId']!,
                  recordedBy: state.uri.queryParameters['recordedBy']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/attendance/:meetingId/:classId',
        builder: (context, state) => TourScreenHost(
          tour: attendanceSessionTour,
          mode: TourLaunchMode.prompt,
          child: AttendanceSessionPage(
            serviceId: state.uri.queryParameters['serviceId']!,
            meetingId: state.pathParameters['meetingId']!,
            classId: state.pathParameters['classId']!,
            recordedBy: state.uri.queryParameters['recordedBy']!,
          ),
        ),
      ),
    ],
  );
}
).firstMatch(path);
        if (serviceMatch != null) {
          final serviceId = serviceMatch.group(1)!;
          final registry = ref.read(serviceFeatureRegistryProvider);
          ServiceFeatureSnapshot flags;
          try {
            flags = await ref.read(serviceFeaturesProvider(serviceId).future);
          } catch (_) {
            flags = ServiceFeatureSnapshot.offlineDefaults(registry);
          }
          final disabledRedirect =
              serviceFeatureRedirectForPath(path, registry, flags);
          if (disabledRedirect != null) return disabledRedirect;
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/app', redirect: (context, state) => '/session'),
      GoRoute(
        path: '/help',
        builder: (context, state) => TourScreenHost(
          tour: helpTour,
          mode: TourLaunchMode.prompt,
          child: HelpPage(
            initialFaqId: state.uri.queryParameters['faqId'],
            initialCategory: state.uri.queryParameters['category'],
          ),
        ),
      ),
      GoRoute(
        path: '/help/:faqId',
        builder: (context, state) => TourScreenHost(
          tour: helpTour,
          mode: TourLaunchMode.prompt,
          child: HelpPage(initialFaqId: state.pathParameters['faqId']),
        ),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => TourScreenHost(
          tour: systemAdminHomeTour,
          role: 'super_admin',
          mode: TourLaunchMode.prompt,
          child: const SystemAdminHomePage(),
        ),
      ),
      GoRoute(
        path: '/admin/servant-registrations',
        builder: (context, state) => TourScreenHost(
          tour: servantRegistrationRequestsTour,
          role: 'super_admin',
          mode: TourLaunchMode.prompt,
          child: const ServantRegistrationRequestsPage(),
        ),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: '/auth/callback',
        builder: (context, state) => const AuthCallbackPage(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const ServantSignUpPage(),
      ),
      GoRoute(
        path: '/session',
        builder: (context, state) => const TourScreenHost(
          tour: sessionGateTour,
          mode: TourLaunchMode.prompt,
          child: SessionGate(),
        ),
      ),
      GoRoute(
        path: '/sync/conflicts',
        builder: (context, state) => const TourScreenHost(
          tour: syncConflictTour,
          mode: TourLaunchMode.prompt,
          child: SyncConflictPage(),
        ),
      ),
      GoRoute(
        path: '/sync',
        builder: (context, state) => const TourScreenHost(
          tour: syncCenterTour,
          mode: TourLaunchMode.prompt,
          child: SyncCenterPage(),
        ),
      ),
      GoRoute(
        path: '/service/:serviceId',
        redirect: (context, state) {
          final servicePath = '/service/${state.pathParameters['serviceId']}';
          return state.uri.path == servicePath
              ? '$servicePath/dashboard'
              : null;
        },
        routes: [
          ShellRoute(
            builder: (context, state, child) => ProviderScope(
              overrides: [
                studentPointsCardsExportCallbackProvider.overrideWithValue((
                  {
                    required BuildContext context,
                    required String serviceId,
                    String? classId,
                    String? className,
                    List<String>? studentIds,
                    required bool singleStudent,
                  }
                ) async {
                  var serviceName = 'خدمة التربية الكنسية';
                  try {
                    final service = await ref
                        .read(serviceRepositoryProvider)
                        .getService(serviceId);
                    serviceName = service?.name ?? serviceName;
                  } catch (_) {
                    // The export dialog still displays the online-only state.
                  }
                  if (!context.mounted) return;
                  await showPointsCardsExportDialog(
                    context,
                    serviceId: serviceId,
                    serviceName: serviceName,
                    classId: classId,
                    className: className,
                    studentIds: studentIds,
                    singleStudent: singleStudent,
                  );
                }),
              ],
              child: ServiceThemeScope(
                child: AppShell(
                  serviceId: state.pathParameters['serviceId']!,
                  child: child,
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'help',
                builder: (context, state) => HelpPage(
                  initialFaqId: state.uri.queryParameters['faqId'],
                  initialCategory: state.uri.queryParameters['category'],
                ),
                routes: [
                  GoRoute(
                    path: ':faqId',
                    builder: (context, state) => HelpPage(
                      initialFaqId: state.pathParameters['faqId'],
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'dashboard',
                builder: (context, state) => ServiceDashboardPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'stage/:stageId',
                builder: (context, state) => StageDashboardPage(
                  serviceId: state.pathParameters['serviceId']!,
                  stageId: state.pathParameters['stageId']!,
                ),
                routes: [
                  GoRoute(
                    path: 'class/:classId',
                    builder: (context, state) => ClassDashboardPage(
                      serviceId: state.pathParameters['serviceId']!,
                      stageId: state.pathParameters['stageId']!,
                      classId: state.pathParameters['classId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'students',
                builder: (context, state) =>
                    StudentsPage(serviceId: state.pathParameters['serviceId']!),
              ),
              GoRoute(
                path: 'attendance',
                builder: (context, state) => MeetingListPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/meetings',
                builder: (context, state) => MeetingSchedulesPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'attendance/class-picker/:meetingId',
                builder: (context, state) => AttendanceClassPickerPage(
                  serviceId: state.pathParameters['serviceId']!,
                  meetingId: state.pathParameters['meetingId']!,
                ),
              ),
              GoRoute(
                path: 'follow-up',
                builder: (context, state) => FollowUpHubPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'reports',
                builder: (context, state) =>
                    ReportsPage(serviceId: state.pathParameters['serviceId']!),
              ),
              GoRoute(
                path: 'prep',
                builder: (context, state) => WeeklyPrepPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'spiritual-notebook',
                builder: (context, state) => SpiritualNotebookPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
                routes: [
                  GoRoute(
                    path: 'student/:membershipId',
                    builder: (context, state) {
                      final extra = state.extra;
                      final navigation = extra is Map<String, dynamic>
                          ? extra
                          : const <String, dynamic>{};
                      return SpiritualNotebookStudentPage(
                        serviceId: state.pathParameters['serviceId']!,
                        membershipId: state.pathParameters['membershipId']!,
                        studentIds:
                            (navigation['studentIds'] as List<dynamic>? ?? const [])
                                .whereType<String>()
                                .toList(),
                        studentIndex:
                            navigation['studentIndex'] as int? ?? 0,
                        weekStart: navigation['weekStart'] as String?,
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                path: 'servants',
                builder: (context, state) => ServantManagementPage(
                  serviceId: state.pathParameters['serviceId']!,
                  openAddOnLoad: state.uri.queryParameters['add'] == 'true',
                ),
              ),
              GoRoute(
                path: 'export',
                builder: (context, state) => ExportPage(
                  serviceId: state.pathParameters['serviceId']!,
                  classId: state.uri.queryParameters['classId'],
                ),
              ),
              GoRoute(
                path: 'graduation',
                builder: (context, state) => ExportPage(
                  serviceId: state.pathParameters['serviceId']!,
                  graduationOnly: true,
                ),
              ),
              GoRoute(
                path: 'my-settings',
                builder: (context, state) => GlobalSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings',
                builder: (context, state) => ServiceSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/branding',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      serviceBrandingAccessProvider(serviceId).future,
                    );
                    return serviceBrandingRedirectTarget(
                      serviceId,
                      allowed,
                    );
                  } catch (_) {
                    return serviceBrandingRedirectTarget(serviceId, false);
                  }
                },
                builder: (context, state) => ServiceBrandingPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/points-store/operators',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreOperatorsAccessProvider(serviceId).future,
                    );
                    return pointsStoreOperatorsRedirectTarget(
                      serviceId,
                      allowed,
                    );
                  } catch (_) {
                    return pointsStoreOperatorsRedirectTarget(serviceId, false);
                  }
                },
                builder: (context, state) => PointsStoreOperatorsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/analytics',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreAnalyticsAccessProvider(serviceId).future,
                    );
                    return pointsStoreAnalyticsRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStoreAnalyticsRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsAnalyticsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/season-reset',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsSeasonResetAccessProvider(serviceId).future,
                    );
                    return pointsSeasonResetRedirectTarget(allowed);
                  } catch (_) {
                    return pointsSeasonResetRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsSeasonResetPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'points-store/cards',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStoreAnalyticsAccessProvider(serviceId).future,
                    );
                    return pointsStoreAnalyticsRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStoreAnalyticsRedirectTarget(false);
                  }
                },
                builder: (context, state) {
                  final serviceId = state.pathParameters['serviceId']!;
                  return PointsCardsPage(
                    serviceId: serviceId,
                    loadServiceName: () async {
                      final service = await ref
                          .read(serviceRepositoryProvider)
                          .getService(serviceId);
                      return service?.name ?? 'خدمة التربية الكنسية';
                    },
                    loadClasses: () async {
                      final repository = ref.read(serviceRepositoryProvider);
                      final stages = await repository.getStages(serviceId);
                      final classes = <PointsCardsClass>[];
                      for (final stage in stages) {
                        for (final item in await repository.getClasses(stage.id)) {
                          classes.add(PointsCardsClass(
                            id: item.id,
                            name: '${stage.name} • ${item.name}',
                          ));
                        }
                      }
                      classes.sort((a, b) => a.name.compareTo(b.name));
                      return classes;
                    },
                  );
                },
              ),
              GoRoute(
                path: 'points-store/pos',
                redirect: (context, state) async {
                  final serviceId = state.pathParameters['serviceId']!;
                  try {
                    final allowed = await ref.read(
                      pointsStorePosAccessProvider(serviceId).future,
                    );
                    return pointsStorePosRedirectTarget(allowed);
                  } catch (_) {
                    return pointsStorePosRedirectTarget(false);
                  }
                },
                builder: (context, state) => PointsStorePosPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/structure',
                builder: (context, state) => StructureSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'settings/system',
                builder: (context, state) => SystemSettingsPage(
                  serviceId: state.pathParameters['serviceId']!,
                ),
              ),
              GoRoute(
                path: 'attendance/session/:meetingId/:classId',
                builder: (context, state) => AttendanceSessionPage(
                  serviceId: state.pathParameters['serviceId']!,
                  meetingId: state.pathParameters['meetingId']!,
                  classId: state.pathParameters['classId']!,
                  recordedBy: state.uri.queryParameters['recordedBy']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/attendance/:meetingId/:classId',
        builder: (context, state) => TourScreenHost(
          tour: attendanceSessionTour,
          mode: TourLaunchMode.prompt,
          child: AttendanceSessionPage(
            serviceId: state.uri.queryParameters['serviceId']!,
            meetingId: state.pathParameters['meetingId']!,
            classId: state.pathParameters['classId']!,
            recordedBy: state.uri.queryParameters['recordedBy']!,
          ),
        ),
      ),
    ],
  );
}
