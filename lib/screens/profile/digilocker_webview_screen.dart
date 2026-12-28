part of '../../main.dart';

const digilockerAtOnce =
    'Get verified at once with DigiLocker, without waiting for our team.';

/// Takes the karigar through DigiLocker. Null once the Aadhaar is verified,
/// otherwise what went wrong, to show them. Throws [ApiException].
Future<String?> runDigilocker(
  BuildContext context,
  WorkerApiService api,
) async {
  final start = await api.startDigilocker();
  final data = start['data'] is Map
      ? Map<String, dynamic>.from(start['data'])
      : start;
  final url = data['authorization_url']?.toString() ?? '';
  final reference = data['reference']?.toString() ?? '';
  final returnPrefix = data['return_url_prefix']?.toString() ?? '';
  if (url.isEmpty || reference.isEmpty || returnPrefix.isEmpty) {
    throw ApiException('DigiLocker could not be started.', statusCode: 0);
  }
  if (!context.mounted) return null;
  final completed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => DigiLockerWebViewPage(
        authorizationUrl: url,
        returnUrlPrefix: returnPrefix,
      ),
    ),
  );
  final outcome = await api.digilockerStatus(reference);
  final nested = outcome['data'] is Map ? outcome['data'] as Map : const {};
  if ((outcome['status'] ?? nested['status'])?.toString() == 'passed') {
    return null;
  }
  return (outcome['message'] ??
          nested['message'] ??
          (completed == true
              ? 'DigiLocker verification was not completed.'
              : 'DigiLocker did not share your Aadhaar. Try again and tap "Allow" at the end, or type your Aadhaar number instead.'))
      .toString();
}

/// Keeps the full DigiLocker → API Setu consent journey inside the app.  The
/// API callback must be allowed to load; only the final return URL completes
/// the flow and closes this page.
class DigiLockerWebViewPage extends StatefulWidget {
  const DigiLockerWebViewPage({
    super.key,
    required this.authorizationUrl,
    required this.returnUrlPrefix,
  });
  final String authorizationUrl, returnUrlPrefix;
  @override
  State<DigiLockerWebViewPage> createState() => _DigiLockerWebViewPageState();
}

class _DigiLockerWebViewPageState extends State<DigiLockerWebViewPage> {
  late final WebViewController _controller;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
          onNavigationRequest: (request) {
            // Do not intercept our callback URL: it fetches the Aadhaar and
            // redirects to the final return URL below.
            if (request.url.startsWith(widget.returnUrlPrefix)) {
              Navigator.of(context).pop(true);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.authorizationUrl));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const AppText(
        'Verify with DigiLocker',
        style: TextStyle(fontSize: 16),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => _controller.reload(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: AppText(
            'Sign in and tap Allow in DigiLocker. We will bring you back automatically.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    ),
  );
}
