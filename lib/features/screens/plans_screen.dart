import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../widgets/numi_loading_animation.dart';

import '../widgets/numi_skeleton.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  // CONFIGURA ESTE DATO ANTES DEL LANZAMIENTO.
  // Escribe el número público de Nequi que recibirá los pagos.
  static const String _nequiRecipient = 'PON_AQUI_EL_NUMERO_NEQUI';

  static final Uri _nequiUri = Uri.parse('https://www.nequi.com.co/');

  bool _loadingPlans = true;
  bool _paypalEnabled = false;
  bool _nequiEnabled = true;

  String? _loadError;
  String? _workingPlanId;

  String? _pendingPaypalPaymentId;
  String? _pendingPaypalPlanTitle;
  bool _checkingPaypal = false;

  List<_BillingPlan> _plans = [];
  late final PageController _pageController;
  int _selectedPage = 0;

  bool get _nequiRecipientConfigured =>
      _nequiRecipient.trim().isNotEmpty &&
      _nequiRecipient != 'PON_AQUI_EL_NUMERO_NEQUI';

  _BillingPlan? get _selectedPlan =>
      _selectedPage == 0 || _plans.isEmpty
          ? null
          : _plans[(_selectedPage - 1).clamp(0, _plans.length - 1).toInt()];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.88);
    _loadPlans();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    if (!mounted) return;

    setState(() {
      _loadingPlans = true;
      _loadError = null;
    });

    try {
      final response = await ApiClient.get('/payments/plans');
      final decoded = ApiClient.decode(response);

      if (decoded is! Map) {
        throw const FormatException('Respuesta de planes inválida.');
      }

      final data = Map<String, dynamic>.from(decoded);
      final rawPlans = data['plans'];

      if (rawPlans is! List) {
        throw const FormatException('No se recibieron los planes.');
      }

      final methods = data['methods'];
      final methodData = methods is Map
          ? Map<String, dynamic>.from(methods)
          : <String, dynamic>{};

      final plans = rawPlans
          .whereType<Map>()
          .map((item) => _BillingPlan.fromJson(Map<String, dynamic>.from(item)))
          .toList();

      if (!mounted) return;

      final featuredIndex = plans.indexWhere((plan) => plan.bestValue);
      final initialPage = featuredIndex >= 0 ? featuredIndex + 1 : 1;

      setState(() {
        _plans = plans;
        _selectedPage = plans.isEmpty ? 0 : initialPage;
        _paypalEnabled = methodData['paypal'] == true;
        _nequiEnabled = methodData['nequi'] == true;
        _loadingPlans = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;
        _pageController.jumpToPage(_selectedPage);
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadingPlans = false;
        _loadError = error is ApiException
            ? error.message
            : AppLocale.t('plans_load_failed');
      });
    }
  }

  String _formatCop(int amount) {
    final digits = amount.toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return 'COP \$$formatted';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _startPaypalCheckout(_BillingPlan plan) async {
    if (!_paypalEnabled) {
      _showMessage('PayPal no está disponible en este momento.');
      return;
    }

    if (_workingPlanId != null || _checkingPaypal) return;

    setState(() => _workingPlanId = plan.id);

    try {
      final response = await ApiClient.post('/payments/paypal/create-order', {
        'packageId': plan.id,
      });

      final decoded = ApiClient.decode(response);
      if (decoded is! Map) {
        throw const FormatException('PayPal devolvió una respuesta inválida.');
      }

      final data = Map<String, dynamic>.from(decoded);
      final paymentId = data['paymentId']?.toString() ?? '';
      final approvalUrl = data['approvalUrl']?.toString() ?? '';

      if (paymentId.isEmpty) {
        throw const FormatException('No se recibió el identificador del pago.');
      }

      final uri = Uri.tryParse(approvalUrl);
      final validPaypalHost =
          uri != null &&
          uri.scheme == 'https' &&
          (uri.host == 'paypal.com' || uri.host.endsWith('.paypal.com'));

      if (!validPaypalHost) {
        throw const FormatException(
          'El enlace de pago de PayPal no es válido.',
        );
      }

      if (!mounted) return;

      setState(() {
        _pendingPaypalPaymentId = paymentId;
        _pendingPaypalPlanTitle = plan.title;
      });

      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened) {
        _showMessage(
          'No pudimos abrir PayPal. Puedes intentarlo de nuevo '
          'o verificar el pago si ya lo completaste.',
        );
      }
    } catch (error) {
      _showMessage(
        error is ApiException
            ? error.message
            : error is FormatException
            ? error.message
            : 'No pudimos iniciar PayPal. Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) {
        setState(() => _workingPlanId = null);
      }
    }
  }

  Future<void> _verifyPaypalPayment() async {
    final paymentId = _pendingPaypalPaymentId;
    if (paymentId == null || paymentId.isEmpty || _checkingPaypal) {
      return;
    }

    setState(() => _checkingPaypal = true);

    try {
      // Esta ruta captura y verifica la orden con PayPal.
      // No basta con consultar el estado ni volver a la aplicación.
      final response = await ApiClient.post('/payments/paypal/capture-order', {
        'paymentId': paymentId,
      });

      final decoded = ApiClient.decode(response);
      if (decoded is! Map) {
        throw const FormatException(
          'No pudimos interpretar la respuesta del pago.',
        );
      }

      final data = Map<String, dynamic>.from(decoded);
      final status = data['status']?.toString().toUpperCase() ?? '';

      if (!mounted) return;

      if (status == 'COMPLETED') {
        setState(() {
          _pendingPaypalPaymentId = null;
          _pendingPaypalPlanTitle = null;
        });

        _showMessage(
          '¡Pago confirmado! El backend reportó la compra como completada.',
        );
      } else if (status == 'PENDING') {
        _showMessage(
          'PayPal todavía no confirma el pago. '
          'Inténtalo de nuevo más tarde.',
        );
      } else if (status == 'FAILED' || status == 'CANCELLED') {
        setState(() {
          _pendingPaypalPaymentId = null;
          _pendingPaypalPlanTitle = null;
        });

        _showMessage('El pago no se completó. Puedes iniciar otra compra.');
      } else {
        _showMessage(
          'El pago todavía no está confirmado. Estado: '
          '${status.isEmpty ? 'desconocido' : status}.',
        );
      }
    } catch (error) {
      _showMessage(
        error is ApiException
            ? error.message
            : 'No pudimos verificar el pago. Vuelve a intentarlo.',
      );
    } finally {
      if (mounted) {
        setState(() => _checkingPaypal = false);
      }
    }
  }

  Future<void> _startNequiPayment(_BillingPlan plan) async {
    if (!_nequiEnabled) {
      _showMessage('Nequi no está disponible en este momento.');
      return;
    }

    // Evita crear solicitudes para un destinatario sin configurar.
    if (_nequiRecipient.trim().isEmpty ||
        _nequiRecipient == 'PON_AQUI_EL_NUMERO_NEQUI') {
      _showMessage(
        'Configura el número receptor de Nequi en plans_screen.dart.',
      );
      return;
    }

    if (_workingPlanId != null || _checkingPaypal) return;

    setState(() => _workingPlanId = plan.id);

    try {
      // Crea una solicitud pendiente que debe aprobarse manualmente.
      final response = await ApiClient.post('/credits/recharge', {
        'packageId': plan.id,
      });

      final decoded = ApiClient.decode(response);
      if (decoded is! Map) {
        throw const FormatException('No pudimos crear la solicitud de Nequi.');
      }

      final data = Map<String, dynamic>.from(decoded);
      final referenceCode = data['referenceCode']?.toString() ?? '';

      if (referenceCode.isEmpty) {
        throw const FormatException(
          'No recibimos el código de referencia del pago.',
        );
      }

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final colors = Theme.of(dialogContext).colorScheme;

          return AlertDialog(
            title: const Text('Pago por Nequi'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Solicitud creada. Tu plan no se activa hasta '
                    'que el pago sea revisado y aprobado.',
                    style: Theme.of(dialogContext).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Plan',
                    style: Theme.of(dialogContext).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    plan.title,
                    style: Theme.of(dialogContext).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Valor mensual',
                    style: Theme.of(dialogContext).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatCop(plan.priceCop),
                    style: Theme.of(dialogContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Enviar pago a',
                    style: Theme.of(dialogContext).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    _nequiRecipient,
                    style: Theme.of(dialogContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _nequiRecipient),
                        );
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text('Número de Nequi copiado.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copiar destinatario'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Referencia de pago',
                    style: Theme.of(dialogContext).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    referenceCode,
                    style: Theme.of(dialogContext).textTheme.titleMedium
                        ?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: referenceCode),
                        );
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text('Referencia copiada.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copiar referencia'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Conserva esta referencia para identificar tu pago. '
                    'La aprobación manual es necesaria para activar el plan.',
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cerrar'),
              ),
              FilledButton(
                onPressed: () async {
                  final opened = await launchUrl(
                    _nequiUri,
                    mode: LaunchMode.externalApplication,
                  );

                  if (!opened && dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('No pudimos abrir el sitio de Nequi.'),
                      ),
                    );
                  }
                },
                child: const Text('Abrir Nequi'),
              ),
            ],
          );
        },
      );
    } catch (error) {
      _showMessage(
        error is ApiException
            ? error.message
            : error is FormatException
            ? error.message
            : 'No pudimos crear la solicitud de Nequi.',
      );
    } finally {
      if (mounted) {
        setState(() => _workingPlanId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final selectedPlan = _selectedPlan;

    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 16, 0),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Volver',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Color(0xFFF4F4F2),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: AppLocale.t('refresh_plans'),
                      onPressed: _loadingPlans ? null : _loadPlans,
                      icon: Icon(
                        Icons.refresh_rounded,
                        color: _loadingPlans
                            ? const Color(0xFF666666)
                            : const Color(0xFFA8A8A8),
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                size.height < 760 ? 20 : 42,
                18,
                12,
              ),
              child: Column(
                children: const [
                  Text(
                    'Mejora tu plan',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFF4F4F2),
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Desbloquea todo el potencial de Numination',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFA5A5A5),
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loadingPlans
                  ? const Center(
                      child: NumiSkeleton(kind: NumiSkeletonKind.plans),
                    )
                  : _loadError != null
                      ? _buildLoadError()
                      : _plans.isEmpty
                          ? _buildEmptyPlans()
                          : PageView.builder(
                              controller: _pageController,
                              itemCount: _plans.length + 1,
                              onPageChanged: (index) {
                                if (mounted) {
                                  setState(() => _selectedPage = index);
                                }
                              },
                              itemBuilder: (context, index) {
                                return AnimatedBuilder(
                                  animation: _pageController,
                                  builder: (context, child) {
                                    final page = _pageController.hasClients
                                        ? (_pageController.page ??
                                            _selectedPage.toDouble())
                                        : _selectedPage.toDouble();
                                    final distance = (page - index).abs();
                                    final scale = (1 - distance * .055)
                                        .clamp(.91, 1.0)
                                        .toDouble();
                                    return Transform.scale(
                                      scale: scale,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 3,
                                          vertical: 8,
                                        ),
                                        child: index == 0
                                            ? _buildBasicPlanCard()
                                            : _buildPlanCard(_plans[index - 1]),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
            ),
            if (!_loadingPlans && _loadError == null && _plans.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 12),
                child: _buildCarouselDots(_plans.length + 1),
              ),
            if (_pendingPaypalPaymentId != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: _buildPaypalPending(),
              ),
            if (!_loadingPlans && _loadError == null && _plans.isNotEmpty)
              _buildPurchaseFooter(selectedPlan),
          ],
        ),
      ),
    );
  }

  Widget _buildCarouselDots(int count) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final selected = index == _selectedPage;
        return GestureDetector(
          onTap: () => _pageController.animateToPage(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: selected ? 10 : 8,
            height: selected ? 10 : 8,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected
                  ? const Color(0xFFF3F0E9)
                  : const Color(0xFF414141),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPurchaseFooter(_BillingPlan? plan) {
    final isBasic = plan == null;
    final canUsePaypal = !isBasic && _paypalEnabled;
    final canUseNequi = !isBasic && _nequiEnabled && _nequiRecipientConfigured;
    final busy = _workingPlanId != null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: canUsePaypal && !busy && !_checkingPaypal
                    ? () => _startPaypalCheckout(plan!)
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF3F0E9),
                  disabledBackgroundColor: const Color(0xFF343434),
                  foregroundColor: const Color(0xFF151515),
                  disabledForegroundColor: const Color(0xFF929292),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF151515),
                        ),
                      )
                    : Text(
                        isBasic
                            ? 'Plan Basic'
                            : _paypalEnabled
                                ? 'Suscribirse con PayPal'
                                : 'PayPal no disponible',
                      ),
              ),
            ),
            if (canUseNequi) ...[
              const SizedBox(height: 7),
              TextButton(
                onPressed: busy ? null : () => _startNequiPayment(plan!),
                child: const Text(
                  'Solicitar pago con Nequi',
                  style: TextStyle(color: Color(0xFFC9C9C9), fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 7),
            Text(
              isBasic
                  ? 'El plan Basic es gratuito.'
                  : canUsePaypal
                      ? 'El pago se procesa en PayPal. Tu plan se activa cuando el servidor confirma el pago.'
                      : 'Comprueba la disponibilidad del método de pago antes de continuar.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF888888),
                fontSize: 11,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError() {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No pudimos cargar los planes',
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              _loadError ?? 'Inténtalo de nuevo.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loadPlans,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasicPlanCard() {
    return const _PlanCarouselCard(
      title: 'Basic',
      price: 'Gratis',
      credits: '2.000 créditos incluidos',
      recommended: false,
      benefits: [
        'Chat de IA para el día a día',
        'Acceso a las funciones esenciales',
        'Coder con capacidad básica',
        'Conectores disponibles',
      ],
    );
  }

  Widget _buildPlanCard(_BillingPlan plan) {
    final title = plan.title.replaceFirst(
      RegExp(r'^Numination\s*', caseSensitive: false),
      '',
    );
    final normalized = title.toUpperCase();
    final benefits = normalized.contains('MAX')
        ? const [
            'Modelos más potentes',
            'Coder avanzado y repositorios',
            'Edición multarchivo y agentes IA',
            'Imágenes y edición prioritaria',
            'Skills avanzadas y memoria de proyectos',
            'Mayor capacidad y prioridad alta',
          ]
        : normalized.contains('BUSINESS')
            ? const [
                'Todo lo incluido en Max',
                'Chats compartidos para equipos',
                'Hasta 10 miembros por espacio',
                'Más créditos para el equipo',
                'Prioridad de procesamiento',
              ]
            : normalized.contains('PRO')
                ? const [
                    'Modelos avanzados',
                    'Coder mejorado',
                    'Generación y edición de imágenes',
                    'Numi Voice',
                    'Skills personalizadas',
                    'Memoria ampliada',
                  ]
                : const [
                    'Más capacidad para tus conversaciones',
                    'Herramientas avanzadas de Numination',
                    'Funciones de creación y desarrollo',
                  ];

    return _PlanCarouselCard(
      title: title,
      price: plan.priceLabel.trim().isNotEmpty
          ? plan.priceLabel.trim()
          : _formatCop(plan.priceCop),
      credits: '${_formatCredits(plan.credits)} créditos al mes',
      recommended: plan.bestValue,
      benefits: benefits,
    );
  }

  Widget _buildPaypalPending() {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compra pendiente',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _pendingPaypalPlanTitle == null
                ? 'Finaliza el pago en PayPal y después verifícalo.'
                : 'Plan: $_pendingPaypalPlanTitle. '
                      'Finaliza el pago en PayPal y después verifícalo.',
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _checkingPaypal ? null : _verifyPaypalPayment,
              icon: _checkingPaypal
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: NumiLoadingAnimation(size: 18),
                    )
                  : const Icon(Icons.verified_outlined),
              label: Text(
                _checkingPaypal ? 'Verificando pago...' : 'Verificar pago',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyPlans() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 30),
      child: Center(child: Text('No hay planes disponibles en este momento.')),
    );
  }

  String _formatCredits(int credits) {
    return credits.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
  }
}

class _BillingPlan {
  const _BillingPlan({
    required this.id,
    required this.title,
    required this.credits,
    required this.priceCop,
    required this.priceLabel,
    required this.bestValue,
  });

  final String id;
  final String title;
  final int credits;
  final int priceCop;
  final String priceLabel;
  final bool bestValue;

  factory _BillingPlan.fromJson(Map<String, dynamic> json) {
    final rawCop = json['priceCop'];
    final rawCredits = json['credits'];

    final priceCop = rawCop is num
        ? rawCop.toInt()
        : int.tryParse('$rawCop') ?? 0;

    final credits = rawCredits is num
        ? rawCredits.toInt()
        : int.tryParse('$rawCredits') ?? 0;

    final id = json['id']?.toString() ?? '';
    final title = json['title']?.toString() ?? id;

    if (id.isEmpty || priceCop <= 0 || credits <= 0) {
      throw const FormatException('El plan recibido no es válido.');
    }

    return _BillingPlan(
      id: id,
      title: title,
      credits: credits,
      priceCop: priceCop,
      priceLabel: json['priceLabel']?.toString() ?? '',
      bestValue: json['bestValue'] == true,
    );
  }
}
class _PlanCarouselCard extends StatelessWidget {
  const _PlanCarouselCard({
    required this.title,
    required this.price,
    required this.credits,
    required this.recommended,
    required this.benefits,
  });

  final String title;
  final String price;
  final String credits;
  final bool recommended;
  final List<String> benefits;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: recommended
              ? const Color(0xFFF2F1ED)
              : const Color(0xFF303030),
          width: recommended ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFFF5F5F3),
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (recommended)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3F0E9),
                    borderRadius: BorderRadius.all(Radius.circular(20)),
                  ),
                  child: const Text(
                    'Recomendado',
                    style: TextStyle(
                      color: Color(0xFF171717),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF4F4F2),
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.8,
                  ),
                ),
              ),
              if (price != 'Gratis') ...[
                const SizedBox(width: 8),
                const Text(
                  '/mes',
                  style: TextStyle(
                    color: Color(0xFF9E9E9E),
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 5),
          Text(
            credits,
            style: const TextStyle(
              color: Color(0xFFB8B8B8),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 22),
          const Divider(color: Color(0xFF303030), height: 1),
          const SizedBox(height: 22),
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                for (final benefit in benefits)
                  _PlanBenefitLine(label: benefit),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanBenefitLine extends StatelessWidget {
  const _PlanBenefitLine({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_rounded,
            size: 19,
            color: Color(0xFFF0F0ED),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFFE2E2E0),
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

