import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../app/design/app_theme.dart';
import '../../../../app/design/logo_palette_extractor.dart';
import '../../../../app/design/service_theme_factory.dart';
import '../../domain/entities/service.dart';

@immutable
class ServicePaletteValue {
  const ServicePaletteValue({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.source,
    required this.hexValid,
    required this.contrastValid,
  });

  final String? primary;
  final String? secondary;
  final String? accent;
  final PaletteSource source;
  final bool hexValid;
  final bool contrastValid;
}

class ServicePaletteEditor extends StatefulWidget {
  const ServicePaletteEditor({
    super.key,
    required this.logoBytes,
    required this.logoRevision,
    this.extractPalette = LogoPaletteExtractor.extract,
    required this.initialPrimary,
    required this.initialSecondary,
    required this.initialAccent,
    required this.initialSource,
    required this.onChanged,
    this.enabled = true,
    this.showLogoPrompt = false,
    this.onDismissLogoPrompt,
  });

  final Uint8List? logoBytes;
  final String logoRevision;
  final Future<List<ServicePaletteSuggestion>> Function(Uint8List bytes)
      extractPalette;
  final String? initialPrimary;
  final String? initialSecondary;
  final String? initialAccent;
  final PaletteSource initialSource;
  final ValueChanged<ServicePaletteValue> onChanged;
  final bool enabled;
  final bool showLogoPrompt;
  final VoidCallback? onDismissLogoPrompt;

  @override
  State<ServicePaletteEditor> createState() => _ServicePaletteEditorState();
}

class _ServicePaletteEditorState extends State<ServicePaletteEditor> {
  late Color? _primary;
  late Color? _secondary;
  late Color? _accent;
  late PaletteSource _source;
  List<ServicePaletteSuggestion> _suggestions = const [];
  bool _loadingSuggestions = false;
  bool _showLogoPrompt = false;
  bool _hexInputValid = true;
  String? _extractionError;
  final _hexControllers = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _primary = ServiceThemeFactory.fromHex(widget.initialPrimary);
    _secondary = ServiceThemeFactory.fromHex(widget.initialSecondary);
    _accent = ServiceThemeFactory.fromHex(widget.initialAccent);
    _source = widget.initialSource;
    _showLogoPrompt = widget.showLogoPrompt;
    _hexControllers['primary'] = TextEditingController();
    _hexControllers['secondary'] = TextEditingController();
    _hexControllers['accent'] = TextEditingController();
    _syncHexFields();
    _loadSuggestions(showPrompt: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notify();
    });
  }

  @override
  void didUpdateWidget(covariant ServicePaletteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showLogoPrompt != widget.showLogoPrompt) {
      _showLogoPrompt = widget.showLogoPrompt;
    }
    final logoRevisionChanged = oldWidget.logoRevision != widget.logoRevision;
    final logoBytesLoaded = oldWidget.logoBytes != widget.logoBytes;
    if (logoRevisionChanged || logoBytesLoaded) {
      if (logoRevisionChanged && _source == PaletteSource.auto) {
        setState(() => _showLogoPrompt = true);
      }
      _loadSuggestions(showPrompt: false);
    }
  }

  @override
  void dispose() {
    for (final controller in _hexControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncHexFields() {
    _hexControllers['primary']!.text = _primary == null ? '' : ServiceThemeFactory.toHex(_primary!);
    _hexControllers['secondary']!.text = _secondary == null ? '' : ServiceThemeFactory.toHex(_secondary!);
    _hexControllers['accent']!.text = _accent == null ? '' : ServiceThemeFactory.toHex(_accent!);
  }

  Color? _value(String key) => switch (key) {
    'primary' => _primary,
    'secondary' => _secondary,
    _ => _accent,
  };

  void _setValue(String key, Color? value, {required bool manual}) {
    setState(() {
      switch (key) {
        case 'primary':
          _primary = value;
          break;
        case 'secondary':
          _secondary = value;
          break;
        case 'accent':
          _accent = value;
          break;
      }
      if (manual) {
        _source = PaletteSource.manual;
        _hexInputValid = true;
        _showLogoPrompt = false;
      }
      _syncHexFields();
    });
    if (manual) widget.onDismissLogoPrompt?.call();
    _notify();
  }

  void _notify() {
    widget.onChanged(ServicePaletteValue(
      primary: _primary == null ? null : ServiceThemeFactory.toHex(_primary!),
      secondary: _secondary == null ? null : ServiceThemeFactory.toHex(_secondary!),
      accent: _accent == null ? null : ServiceThemeFactory.toHex(_accent!),
      source: _source,
      hexValid: _hexInputValid,
      contrastValid: _passes('primary', _effective('primary')) &&
          _passes('secondary', _effective('secondary')) &&
          _passes('accent', _effective('accent')),
    ));
  }

  Future<void> _loadSuggestions({required bool showPrompt}) async {
    final bytes = widget.logoBytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      setState(() {
        _suggestions = const [LogoPaletteExtractor.warmNavySuggestion];
        _extractionError = 'لا تتوفر صورة شعار لتحليلها؛ يمكنك استخدام ألوان Warm Navy الافتراضية.';
        if (showPrompt) _showLogoPrompt = true;
      });
      return;
    }
    setState(() {
      _loadingSuggestions = true;
      _extractionError = null;
    });
    try {
      final suggestions = await widget.extractPalette(bytes);
      if (!mounted) return;
      setState(() {
        _suggestions = suggestions;
        _loadingSuggestions = false;
        if (suggestions.length == 1 && suggestions.single.isDefault) {
          _extractionError = 'لم نعثر على ألوان واضحة في الشعار؛ نعرض ألوان Warm Navy الافتراضية.';
        }
        if (showPrompt) _showLogoPrompt = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSuggestions = false;
        _extractionError = 'تعذر قراءة الشعار لاستخراج الألوان. جرّب صورة PNG أو JPG أو WebP سليمة.';
      });
    }
  }

  void _dismissLogoPrompt() {
    setState(() => _showLogoPrompt = false);
    widget.onDismissLogoPrompt?.call();
  }

  void _select(ServicePaletteSuggestion suggestion) {
    setState(() {
      _primary = ServiceThemeFactory.ensureContrast(suggestion.primary, ServiceThemeFactory.onPrimaryText);
      _secondary = ServiceThemeFactory.ensureContrast(
        suggestion.secondary,
        ServiceThemeFactory.onSecondaryText,
      );
      _accent = ServiceThemeFactory.ensureContrast(suggestion.accent, ServiceThemeFactory.onPrimaryText);
      _source = PaletteSource.auto;
      _hexInputValid = true;
      _showLogoPrompt = false;
      _syncHexFields();
    });
    widget.onDismissLogoPrompt?.call();
    _notify();
  }

  void _reset() {
    setState(() {
      _primary = null;
      _secondary = null;
      _accent = null;
      _source = PaletteSource.auto;
      _hexInputValid = true;
      _showLogoPrompt = false;
      _syncHexFields();
    });
    widget.onDismissLogoPrompt?.call();
    _notify();
  }

  void _editHex(String key, String value) {
    if (!widget.enabled) return;
    final normalized = ServiceThemeFactory.normalizeHex(value.trim());
    if (normalized == null) {
      setState(() => _hexInputValid = false);
      _notify();
      return;
    }
    _hexInputValid = true;
    _setValue(key, ServiceThemeFactory.fromHex(normalized), manual: true);
  }

  void _autoFix(String key) {
    final color = _value(key);
    if (color == null) return;
    final foreground = key == 'secondary'
        ? ServiceThemeFactory.onSecondaryText
        : ServiceThemeFactory.onPrimaryText;
    _setValue(
      key,
      ServiceThemeFactory.ensureContrast(color, foreground),
      manual: true,
    );
  }

  bool _passes(String key, Color color) {
    final foreground = key == 'secondary'
        ? ServiceThemeFactory.onSecondaryText
        : ServiceThemeFactory.onPrimaryText;
    return ServiceThemeFactory.contrastRatio(foreground, color) >= 4.5;
  }

  Color _effective(String key) {
    return switch (key) {
      'primary' => _primary ?? LogoPaletteExtractor.warmNavySuggestion.primary,
      'secondary' => _secondary ?? LogoPaletteExtractor.warmNavySuggestion.secondary,
      _ => _accent ?? LogoPaletteExtractor.warmNavySuggestion.accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = <(String, String)>[
      ('primary', 'اللون الأساسي'),
      ('secondary', 'اللون الثانوي'),
      ('accent', 'لون التمييز'),
    ];
    return Card(
      key: const Key('branding_palette_section'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ألوان الخدمة', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'اختر اقتراحًا من الشعار أو اضبط الألوان يدويًا. ستظهر المعاينة في الوضعين الفاتح والداكن.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_showLogoPrompt) ...[
              const SizedBox(height: 12),
              MaterialBanner(
                content: const Text('تغيّر شعار الخدمة. هل تريد استخراج اقتراحات ألوان جديدة؟'),
                leading: const Icon(Icons.palette_outlined),
                actions: [
                  TextButton(
                    onPressed: _dismissLogoPrompt,
                    child: const Text('ليس الآن'),
                  ),
                  TextButton(
                    onPressed: _loadingSuggestions ? null : () {
                      _dismissLogoPrompt();
                      _loadSuggestions(showPrompt: false);
                    },
                    child: const Text('استخراج اقتراحات'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('branding_palette_reextract'),
                    onPressed: _loadingSuggestions ? null : () {
                      _dismissLogoPrompt();
                      _loadSuggestions(showPrompt: false);
                    },
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('إعادة الاقتراح من الشعار'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextButton(
                    key: const Key('branding_palette_reset'),
                    onPressed: widget.enabled ? _reset : null,
                    child: const Text('العودة للألوان الافتراضية'),
                  ),
                ),
              ],
            ),
            if (_loadingSuggestions)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: LinearProgressIndicator(),
              ),
            if (_extractionError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _extractionError!,
                  key: const Key('branding_palette_note'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('اقتراحات الألوان', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              for (var index = 0; index < _suggestions.length; index++)
                _suggestionCard(_suggestions[index], index),
            ],
            const Divider(height: 28),
            Text('تعديل يدوي', style: Theme.of(context).textTheme.titleSmall),
            for (final item in colors)
              _colorEditor(item.$1, item.$2),
            const Divider(height: 28),
            Text('معاينة مباشرة', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            _preview(Brightness.light, 'فاتح'),
            const SizedBox(height: 10),
            _preview(Brightness.dark, 'داكن'),
          ],
        ),
      ),
    );
  }

  Widget _suggestionCard(ServicePaletteSuggestion suggestion, int index) {
    final selected = _source == PaletteSource.auto &&
        _primary == suggestion.primary &&
        _secondary == suggestion.secondary &&
        _accent == suggestion.accent;
    return Card(
      key: Key('branding_palette_suggestion_$index'),
      child: InkWell(
        onTap: widget.enabled ? () => _select(suggestion) : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(suggestion.label, style: Theme.of(context).textTheme.labelLarge)),
                  if (selected) const Icon(Icons.check_circle),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _swatch(suggestion.primary, 'أساسي'),
                  _swatch(suggestion.secondary, 'ثانوي'),
                  _swatch(suggestion.accent, 'تمييز'),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _miniPreview(suggestion, Brightness.light)),
                  const SizedBox(width: 8),
                  Expanded(child: _miniPreview(suggestion, Brightness.dark)),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: widget.enabled ? () => _select(suggestion) : null,
                  child: const Text('استخدام هذه الألوان'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatch(Color color, String label) => Expanded(
    child: Column(
      children: [
        Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
  );

  Widget _miniPreview(ServicePaletteSuggestion suggestion, Brightness brightness) {
    final scheme = ServiceThemeFactory.buildColorScheme(
      primary: suggestion.primary,
      secondary: suggestion.secondary,
      accent: suggestion.accent,
      brightness: brightness,
    );
    return Theme(
      data: (brightness == Brightness.dark ? AppTheme.dark : AppTheme.light)
          .copyWith(colorScheme: scheme),
      child: Builder(builder: (context) => Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 34,
              child: AppBar(
                automaticallyImplyLeading: false,
                toolbarHeight: 34,
                centerTitle: true,
                elevation: 0,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                title: Text(
                  'شريط علوي',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            FilledButton(
              onPressed: () {},
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 26),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('زر'),
            ),
            const SizedBox(height: 5),
            Card(
              margin: EdgeInsets.zero,
              color: scheme.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  'بطاقة',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              children: [
                Chip(
                  label: const Text('شارة'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: scheme.secondary,
                  labelStyle: TextStyle(color: scheme.onSecondary),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
            Text('نص تجريبي', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      )),
    );
  }

  Widget _colorEditor(String key, String label) {
    final color = _effective(key);
    final hsl = HSLColor.fromColor(color);
    final passes = _passes(key, color);
    final controller = _hexControllers[key]!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
              SizedBox(
                width: 112,
                child: TextField(
                  key: Key('branding_palette_hex_$key'),
                  controller: controller,
                  enabled: widget.enabled,
                  textCapitalization: TextCapitalization.characters,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '#RRGGBB',
                    errorText: controller.text.isEmpty || ServiceThemeFactory.normalizeHex(controller.text) != null
                        ? null
                        : 'صيغة غير صحيحة',
                  ),
                  onChanged: (value) => _editHex(key, value),
                ),
              ),
            ],
          ),
          if (!passes)
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 18),
                const SizedBox(width: 6),
                const Expanded(child: Text('التباين أقل من 4.5:1')),
                TextButton(
                  key: Key('branding_palette_fix_$key'),
                  onPressed: widget.enabled ? () => _autoFix(key) : null,
                  child: const Text('إصلاح تلقائي'),
                ),
              ],
            ),
          _sliderRow('درجة اللون', hsl.hue, 0, 360, (v) {
            _setValue(key, hsl.withHue(v).toColor(), manual: true);
          }),
          _sliderRow('التشبع', hsl.saturation, 0, 1, (v) {
            _setValue(key, hsl.withSaturation(v).toColor(), manual: true);
          }),
          _sliderRow('الإضاءة', hsl.lightness, 0, 1, (v) {
            _setValue(key, hsl.withLightness(v).toColor(), manual: true);
          }),
        ],
      ),
    );
  }

  Widget _sliderRow(String label, double value, double min, double max, ValueChanged<double> onChanged) =>
      Row(
        children: [
          SizedBox(width: 68, child: Text(label, style: Theme.of(context).textTheme.labelSmall)),
          Expanded(child: Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: widget.enabled ? onChanged : null)),
        ],
      );

  Widget _preview(Brightness brightness, String label) {
    final scheme = ServiceThemeFactory.buildColorScheme(
      primary: _primary,
      secondary: _secondary,
      accent: _accent,
      brightness: brightness,
    );
    final sample = ServicePaletteSuggestion(
      primary: scheme.primary,
      secondary: scheme.secondary,
      accent: scheme.tertiary,
      label: label,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('الوضع $label', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        _miniPreview(sample, brightness),
      ],
    );
  }
}
