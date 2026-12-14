import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/ui/app_ui.dart';
import '../../../app/ui/responsive.dart';
import '../domain/entities/points_analytics.dart';
import 'points_analytics_error_messages.dart';
import 'points_analytics_providers.dart';

class PointsAnalyticsPage extends ConsumerStatefulWidget {
  const PointsAnalyticsPage({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<PointsAnalyticsPage> createState() =>
      _PointsAnalyticsPageState();
}

class _PointsAnalyticsPageState extends ConsumerState<PointsAnalyticsPage> {
  static const _currentSeason = 'current';
  static const _allSeasons = 'all';

  StreamSubscription<bool>? _connectivitySubscription;
  List<PointsAnalyticsSeason> _seasons = const [];
  PointsAnalyticsResult? _result;
  PointsAnalyticsMetric _metric = PointsAnalyticsMetric.earned;
  String _selectedSeason = _currentSeason;
  bool _connectionChecked = false;
  bool _isOnline = false;
  bool _loading = true;
  bool _seasonsLoaded = false;
  bool _accessDenied = false;
  String? _errorMessage;
  int _requestVersion = 0;

  bool get _isAllSeasons => _selectedSeason == _allSeasons;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final allowed = await ref.read(
        pointsStoreAnalyticsAccessProvider(widget.serviceId).future,
      );
      if (!mounted) return;
      if (!allowed) {
        setState(() {
          _accessDenied = true;
          _loading = false;
          _connectionChecked = true;
        });
        return;
      }

      final connectivity = ref.read(pointsAnalyticsConnectivityProvider);
      final online = await connectivity.isOnline;
      if (!mounted) return;
      setState(() {
        _connectionChecked = true;
        _isOnline = online;
      });
      _connectivitySubscription =
          connectivity.onConnectivityChanged.listen(_onConnectivityChanged);
      if (online) {
        await _loadData();
      } else {
        setState(() {
          _loading = false;
          _seasons = const [];
          _result = null;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _connectionChecked = true;
        _loading = false;
        _errorMessage = pointsAnalyticsErrorMessage(error);
      });
    }
  }

  void _onConnectivityChanged(bool online) {
    if (!mounted || online == _isOnline) return;
    setState(() {
      _isOnline = online;
      _errorMessage = null;
      if (!online) {
        _loading = false;
        _seasons = const [];
        _result = null;
        _seasonsLoaded = false;
      }
    });
    if (online) _loadData();
  }

  Future<void> _loadData() async {
    if (!_isOnline || _accessDenied) return;
    final request = ++_requestVersion;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final seasons = await ref
          .read(pointsAnalyticsRepositoryProvider)
          .getSeasons(serviceId: widget.serviceId);
      if (!mounted || request != _requestVersion) return;
      final current = seasons.where((season) => season.isCurrent).firstOrNull;
      setState(() {
        _seasons = seasons;
        _seasonsLoaded = true;
        if (_selectedSeason != _allSeasons &&
            _selectedSeason != _currentSeason &&
            !seasons.any((season) => season.id == _selectedSeason)) {
          _selectedSeason = current == null
              ? _currentSeason
              : _currentSeason;
        }
      });
      await _loadAnalytics(requestVersion: request, showLoading: false);
    } catch (error) {
      if (!mounted || request != _requestVersion) return;
      setState(() {
        _loading = false;
        _errorMessage = pointsAnalyticsErrorMessage(error);
      });
    }
  }

  Future<void> _loadAnalytics({
    int? requestVersion,
    bool showLoading = true,
  }) async {
    if (!_isOnline || !_seasonsLoaded) return;
    final request = requestVersion ?? ++_requestVersion;
    final selectedSeasonId = _selectedSeason == _currentSeason ||
            _selectedSeason == _allSeasons
        ? null
        : _selectedSeason;
    if (showLoading) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      final result = await ref
          .read(pointsAnalyticsRepositoryProvider)
          .getAnalytics(
            serviceId: widget.serviceId,
            metric: _metric,
            seasonId: selectedSeasonId,
            allSeasons: _isAllSeasons,
          );
      if (!mounted || request != _requestVersion) return;
      setState(() {
        _result = result;
        _loading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted || request != _requestVersion) return;
      setState(() {
        _result = null;
        _loading = false;
        _errorMessage = pointsAnalyticsErrorMessage(error);
      });
    }
  }

  void _changeMetric(PointsAnalyticsMetric metric) {
    if (_isAllSeasons && metric == PointsAnalyticsMetric.balance) return;
    if (metric == _metric) return;
    setState(() => _metric = metric);
    _loadAnalytics();
  }

  void _changeSeason(String? season) {
    if (season == null || season == _selectedSeason) return;
    setState(() {
      _selectedSeason = season;
      if (season == _allSeasons && _metric == PointsAnalyticsMetric.balance) {
        _metric = PointsAnalyticsMetric.earned;
      }
    });
    _loadAnalytics();
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(
      pointsStoreAnalyticsAccessProvider(widget.serviceId),
    );
    return access.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'غير مسموح',
        message: 'لا تملك صلاحية عرض تحليلات النقاط لهذه الخدمة.',
      ),
      data: (allowed) {
        if (!allowed || _accessDenied) {
          return const EmptyState(
            icon: Icons.lock_outline_rounded,
            title: 'غير مسموح',
            message: 'هذه الشاشة متاحة لقيادة الخدمة فقط.',
          );
        }
        if (!_connectionChecked) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!_isOnline) {
          return const EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'غير متصل بالإنترنت',
            message: 'هذه الشاشة تحتاج اتصالاً بالإنترنت',
          );
        }
        if (_loading && !_seasonsLoaded) {
          return const Center(child: CircularProgressIndicator());
        }
        return _buildContent(context);
      },
    );
  }

  Widget _buildContent(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppContent(
      maxWidth: 1120,
      child: ListView(
        key: const Key('points_analytics_scroll'),
        children: [
          const ResponsiveHeaderRow(
            title: 'تحليلات النقاط',
            subtitle: 'صورة إحصائية لحركة النقاط وتوزيعها بين التلاميذ',
          ),
          const SizedBox(height: 12),
          _buildControls(context),
          const SizedBox(height: 16),
          if (_errorMessage != null)
            StatusBanner(
              icon: Icons.error_outline_rounded,
              title: 'تعذر تحميل التحليلات',
              message: _errorMessage,
              tone: StatusTone.error,
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_result != null) ...[
            if (!_result!.hasMembers)
              const EmptyState(
                icon: Icons.groups_outlined,
                title: 'لا يوجد تلاميذ نشطون',
                message: 'لا توجد عضويات نشطة في هذا النطاق لعرض الإحصائيات.',
              )
            else ...[
              if (!_result!.hasMetricPoints)
                const StatusBanner(
                  icon: Icons.info_outline_rounded,
                  title: 'لا توجد نقاط في هذا المؤشر',
                  message: 'كل القيم في النطاق المحدد تساوي صفرًا.',
                ),
              const ModernSectionHeader(title: 'ملخص الإحصائيات'),
              _summaryGrid(context, _result!.summary),
              const SizedBox(height: 20),
              const ModernSectionHeader(
                title: 'توزيع النقاط',
                subtitle: 'عدد التلاميذ داخل كل نطاق من القيم',
              ),
              _histogramChart(context, _result!.buckets),
              const SizedBox(height: 20),
              const ModernSectionHeader(
                title: 'الحركة الأسبوعية',
                subtitle: 'المكتسب مقابل المصروف حسب تاريخ القيد في الدفتر',
              ),
              _weeklyChart(context, _result!.weeklySeries),
              const SizedBox(height: 20),
              const ModernSectionHeader(
                title: 'أعلى 10 تلاميذ',
                subtitle: 'التلاميذ أصحاب أعلى قيمة موجبة في المؤشر المحدد',
              ),
              _topStudents(context, _result!.topStudents),
            ],
          ] else if (_errorMessage == null)
            const EmptyState(
              icon: Icons.query_stats_rounded,
              title: 'لا توجد بيانات للعرض',
              message: 'جرّب تحديث الشاشة أو اختيار نطاق آخر.',
            ),
          const SizedBox(height: 24),
          if (_result != null && _result!.startedAt != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _scopeDescription(_result!),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المؤشر',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final metric in PointsAnalyticsMetric.values)
                ChoiceChip(
                  key: Key('points_analytics_metric_${metric.rpcValue}'),
                  label: Text(metric.label),
                  selected: _metric == metric,
                  onSelected: _isAllSeasons &&
                          metric == PointsAnalyticsMetric.balance
                      ? null
                      : (_) => _changeMetric(metric),
                ),
            ],
          ),
          if (_isAllSeasons) ...[
            const SizedBox(height: 6),
            Text(
              'الرصيد الحالي متاح لموسم واحد فقط لأن الرصيد يُعاد ضبطه مع بداية كل موسم.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'نطاق الموسم',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('points_analytics_season_selector'),
            initialValue: _selectedSeason,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            items: [
              const DropdownMenuItem(
                value: _currentSeason,
                child: Text('الموسم الحالي'),
              ),
              for (final season in _seasons.where((item) => !item.isCurrent))
                DropdownMenuItem(
                  value: season.id,
                  child: Text(_seasonLabel(season)),
                ),
              const DropdownMenuItem(
                value: _allSeasons,
                child: Text('كل المواسم'),
              ),
            ],
            onChanged: _changeSeason,
          ),
        ],
      ),
    );
  }

  Widget _summaryGrid(BuildContext context, PointsAnalyticsSummary summary) {
    final scheme = Theme.of(context).colorScheme;
    final cards = <Widget>[
      _summaryCard('عدد التلاميذ', _integer(summary.membersCount), Icons.groups_rounded, scheme.primary, 'members_count'),
      _summaryCard('المتوسط', _decimal(summary.mean), Icons.functions_rounded, scheme.secondary, 'mean'),
      _summaryCard('الوسيط', _decimal(summary.median), Icons.align_horizontal_center_rounded, scheme.tertiary, 'median'),
      _summaryCard('الأقل', _decimal(summary.min), Icons.south_rounded, scheme.error, 'min'),
      _summaryCard('الأعلى', _decimal(summary.max), Icons.north_rounded, scheme.primary, 'max'),
      _summaryCard('المدى', _decimal(summary.range), Icons.swap_vert_rounded, scheme.secondary, 'range'),
      _summaryCard('الربع الأول', _decimal(summary.q1), Icons.looks_one_rounded, scheme.tertiary, 'q1'),
      _summaryCard('الربع الثالث', _decimal(summary.q3), Icons.looks_3_rounded, scheme.primary, 'q3'),
    ];
    return ResponsiveMetricGrid(spacing: 10, children: cards);
  }

  Widget _summaryCard(
    String label,
    String value,
    IconData icon,
    Color color,
    String keyName,
  ) {
    return ModernMetricCard(
      key: Key('analytics_summary_$keyName'),
      label: label,
      value: value,
      icon: icon,
      color: color,
    );
  }

  Widget _histogramChart(
    BuildContext context,
    List<PointsAnalyticsBucket> buckets,
  ) {
    if (buckets.isEmpty) {
      return const AppCard(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا توجد قيم كافية لعرض التوزيع.'),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = math.max(
            constraints.maxWidth,
            buckets.length * 58.0,
          );
          final maxCount = buckets.fold<int>(
            0,
            (current, item) => math.max(current, item.count),
          );
          return SingleChildScrollView(
            key: const Key('points_analytics_histogram_scroll'),
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              height: 228,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: math.max(1, maxCount * 1.2),
                  barGroups: [
                    for (var index = 0; index < buckets.length; index++)
                      BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: buckets[index].count.toDouble(),
                            width: 22,
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ],
                      ),
                  ],
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: scheme.outlineVariant,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(
                            _integer(value.round()),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= buckets.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              _bucketLabel(buckets[index]),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                duration: const Duration(milliseconds: 250),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _weeklyChart(
    BuildContext context,
    List<PointsAnalyticsWeek> weeks,
  ) {
    if (weeks.isEmpty) {
      return const AppCard(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا توجد حركة نقاط مسجلة في هذا النطاق حتى الآن.'),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final earned = weeks.map((item) => item.earned.toDouble()).toList();
    final spent = weeks.map((item) => item.spent.toDouble()).toList();
    final values = [...earned, ...spent];
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final span = maxValue - minValue;
    final minY = minValue == maxValue ? minValue - 1 : minValue - span * 0.12;
    final maxY = minValue == maxValue ? maxValue + 1 : maxValue + span * 0.12;
    return AppCard(
      child: Column(
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _legend(context, scheme.primary, 'المكتسب'),
              _legend(context, scheme.tertiary, 'المصروف'),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = math.max(
                constraints.maxWidth,
                weeks.length * 68.0,
              );
              return SingleChildScrollView(
                key: const Key('points_analytics_weekly_scroll'),
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: 230,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: math.max(1, weeks.length - 1).toDouble(),
                      minY: minY,
                      maxY: maxY,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: scheme.outlineVariant,
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 42,
                            getTitlesWidget: (value, meta) => SideTitleWidget(
                              meta: meta,
                              child: Text(
                                _integer(value.round()),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            reservedSize: 34,
                            getTitlesWidget: (value, meta) {
                              final index = value.toInt();
                              if (index < 0 || index >= weeks.length) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                child: Text(
                                  DateFormat('d/M', 'ar').format(
                                    weeks[index].weekStart,
                                  ),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        _line(earned, scheme.primary),
                        _line(spent, scheme.tertiary),
                      ],
                    ),
                    duration: const Duration(milliseconds: 250),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  LineChartBarData _line(List<double> values, Color color) {
    return LineChartBarData(
      spots: [
        for (var index = 0; index < values.length; index++)
          FlSpot(index.toDouble(), values[index]),
      ],
      isCurved: true,
      color: color,
      barWidth: 3,
      dotData: FlDotData(show: true),
    );
  }

  Widget _legend(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _topStudents(
    BuildContext context,
    List<PointsAnalyticsTopStudent> students,
  ) {
    if (students.isEmpty) {
      return const AppCard(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا يوجد تلاميذ بقيم موجبة في هذا المؤشر.'),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var index = 0; index < students.length; index++) ...[
            if (index > 0) Divider(height: 1, color: scheme.outlineVariant),
            ListTile(
              key: Key('analytics_top_student_$index'),
              leading: CircleAvatar(
                backgroundColor: scheme.surfaceContainerHighest,
                foregroundColor: scheme.onSurface,
                child: Text(_integer(index + 1)),
              ),
              title: Text(
                students[index].displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: students[index].className == null
                  ? null
                  : Text(
                      students[index].className!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: Text(
                _decimal(students[index].value),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _scopeDescription(PointsAnalyticsResult result) {
    final dateFormat = DateFormat('dd/MM/yyyy', 'ar');
    final start = result.startedAt == null
        ? '—'
        : dateFormat.format(result.startedAt!);
    final end = result.endedAt == null
        ? (result.allSeasons ? 'مفتوح' : 'حتى الآن')
        : dateFormat.format(result.endedAt!);
    return result.allSeasons
        ? 'كل المواسم: $start — $end'
        : 'الفترة: $start — $end';
  }

  String _seasonLabel(PointsAnalyticsSeason season) {
    final dateFormat = DateFormat('dd/MM/yyyy', 'ar');
    final end = season.endedAt == null
        ? 'مفتوح'
        : dateFormat.format(season.endedAt!);
    return 'موسم سابق: ${dateFormat.format(season.startedAt)} — $end';
  }

  String _bucketLabel(PointsAnalyticsBucket bucket) {
    if (bucket.from == bucket.to) return _integer(bucket.from.round());
    return '${_integer(bucket.from.round())}–${_integer(bucket.to.round())}';
  }

  String _integer(num value) => NumberFormat.decimalPattern('ar').format(value);

  String _decimal(num value) => NumberFormat('0.0', 'ar').format(value);
}
