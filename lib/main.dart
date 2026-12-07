import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ad_stub.dart' if (dart.library.io) 'package:google_mobile_ads/google_mobile_ads.dart';
import 'abas_conteudo.dart';
import 'tela_player.dart';

const String kDomGithub = 'raw.githubusercontent' '.com';
const String kDomPlay = 'play.google' '.com';
const String kDomSite = 'lazaro94alves.github' '.io';
const String kDomWhats = 'api.whatsapp' '.com';

final Uri kCatalogoUri = Uri.https(
  kDomGithub,
  '/lazaro94alves/lzr-tv/main/catalogo.json',
);

const String kBannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';
const String kInterstitialAdUnitId = 'ca-app-pub-3940256099942544/1033173712';

final Set<String> _itensLiberadosNaSessao = {};

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await MobileAds.instance.initialize();
  }
  runApp(const LzrTvApp());
}

class LzrTvApp extends StatelessWidget {
  const LzrTvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LZR TV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        primaryColor: const Color(0xFFD4AF37),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFD4AF37),
          secondary: Color(0xFFFFD700),
          surface: Color(0xFF161616),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0A0A0A),
          foregroundColor: Color(0xFFD4AF37),
          elevation: 0,
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Color(0xFF121212),
          selectedItemColor: Color(0xFFD4AF37),
          unselectedItemColor: Colors.grey,
          type: BottomNavigationBarType.fixed,
        ),
      ),
      home: const TelaPrincipal(),
    );
  }
}

String normalizarTexto(String texto) {
  const comAcento = 'ÀÁÂÃÄÅàáâãäåÒÓÔÕÖØòóôõöøÈÉÊËèéêëÇçÌÍÎÏìíîïÙÚÛÜùúûüÿÑñ';
  const semAcento = 'AAAAAAaaaaaaOOOOOOooooooEEEEeeeeCcIIIIiiiiUUUUuuuuyNn';
  String res = texto.toLowerCase();
  for (int i = 0; i < comAcento.length; i++) {
    res = res.replaceAll(comAcento[i].toLowerCase(), semAcento[i].toLowerCase());
  }
  return res.trim();
}

class TelaPrincipal extends StatefulWidget {
  const TelaPrincipal({super.key});

  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  int _abaAtual = 0;
  final TextEditingController _buscaController = TextEditingController();
  String _termoBusca = '';

  bool _carregando = true;
  String _linkPlayStore = Uri.https(
    kDomPlay,
    '/store/apps/details',
    {'id': 'com.lazaro.lzrtv'},
  ).toString();
  String _linkSite = Uri.https(kDomSite, '/lzr-tv/').toString();

  List<dynamic> _futebol = [];
  List<dynamic> _tv = [];
  List<dynamic> _filmesSeries = [];
  List<dynamic> _radios = [];
  List<String> _favoritosIds = [];

  BannerAd? _bannerPrincipal;
  bool _bannerPronto = false;
  InterstitialAd? _interstitialAd;

  @override
  void initState() {
    super.initState();
    _carregarFavoritos();
    _carregarDados();
    if (!kIsWeb) {
      _iniciarBanner();
      _carregarIntersticial();
    }
  }

  void _iniciarBanner() {
    _bannerPrincipal = BannerAd(
      adUnitId: kBannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _bannerPronto = true);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  void _carregarIntersticial() {
    InterstitialAd.load(
      adUnitId: kInterstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitialAd = ad,
        onAdFailedToLoad: (_) => _interstitialAd = null,
      ),
    );
  }

  Future<void> _carregarFavoritos() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _favoritosIds = prefs.getStringList('favoritos_lzrtv') ?? [];
    });
  }

  Future<void> _alternarFavorito(String id) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      if (_favoritosIds.contains(id)) {
        _favoritosIds.remove(id);
      } else {
        _favoritosIds.add(id);
      }
    });
    await prefs.setStringList('favoritos_lzrtv', _favoritosIds);
  }

  Future<void> _carregarDados() async {
    setState(() => _carregando = true);
    try {
      final resp = await http.get(kCatalogoUri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final dados = jsonDecode(utf8.decode(resp.bodyBytes));
        _linkPlayStore = dados['config']?['link_play_store'] ?? _linkPlayStore;
        _linkSite = dados['config']?['link_site_iphone'] ?? _linkSite;
        _futebol = dados['futebol'] ?? [];
        _tv = dados['tv'] ?? [];
        _filmesSeries = dados['filmes_series'] ?? [];
        _radios = List<dynamic>.from(dados['radios_destaque'] ?? []);
      }
    } catch (_) {
      _radios = [];
    }

    await _carregarRadiosBrasil();
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _carregarRadiosBrasil() async {
    const sufixo = '.api.radio-browser' '.info';
    const prefixos = ['de1', 'at1', 'nl1'];
    for (final p in prefixos) {
      try {
        final uri = Uri.https(
          '$p$sufixo',
          '/json/stations/bycountrycodeexact/BR',
          {'limit': '300', 'order': 'clickcount', 'reverse': 'true'},
        );
        final r = await http.get(uri).timeout(const Duration(seconds: 5));
        if (r.statusCode == 200) {
          final List lista = jsonDecode(utf8.decode(r.bodyBytes));
          for (final st in lista) {
            final streamUrl = (st['url_resolved'] ?? st['url'] ?? '').toString();
            if (streamUrl.isEmpty) continue;
            if (kIsWeb && !streamUrl.startsWith('https:')) continue;
            _radios.add({
              'id': 'rb_${st['stationuuid']}',
              'nome': (st['name'] ?? 'Rádio Brasil').toString().trim(),
              'estado': (st['state'] ?? 'BR').toString(),
              'estilo': (st['tags'] ?? 'Ao Vivo').toString(),
              'url': streamUrl,
              'tags': '${st['name']} ${st['state']} ${st['tags']}',
            });
          }
          break;
        }
      } catch (_) {}
    }
  }

  void _abrirComRegraDeAnuncio({
    required String sessaoId,
    required String titulo,
    required String subtitulo,
    required String tipo,
    required String destino,
    bool ehFilmeOuSerie = false,
  }) {
    void irParaPlayer() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TelaPlayer(
            titulo: titulo,
            subtitulo: subtitulo,
            tipo: tipo,
            destino: destino,
            ehFilmeOuSerie: ehFilmeOuSerie,
          ),
        ),
      );
    }

    if (!kIsWeb && !_itensLiberadosNaSessao.contains(sessaoId) && _interstitialAd != null) {
      _itensLiberadosNaSessao.add(sessaoId);
      _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _carregarIntersticial();
          irParaPlayer();
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          _carregarIntersticial();
          irParaPlayer();
        },
      );
      _interstitialAd!.show();
    } else {
      _itensLiberadosNaSessao.add(sessaoId);
      irParaPlayer();
    }
  }

  Future<void> _compartilharWhatsApp(String mensagem) async {
    final uri = Uri.https(kDomWhats, '/send', {'text': mensagem});
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _buscaController.dispose();
    _bannerPrincipal?.dispose();
    _interstitialAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/logo.png',
                width: 38,
                height: 38,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.live_tv, color: Color(0xFFD4AF37)),
              ),
            ),
            const SizedBox(width: 10),
            const Text('LZR TV', style: TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar Catálogo',
            icon: const Icon(Icons.refresh, color: Color(0xFFD4AF37)),
            onPressed: _carregarDados,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.phone_android, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
