import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ad_stub.dart' if (dart.library.io) 'package:google_mobile_ads/google_mobile_ads.dart';
import 'tela_player.dart';

const String kCatalogoUrl = 'https://githubusercontent.com'
    'lazaro94alves/lzr-tv/main/catalogo.json';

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

String _normalizar(String texto) {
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
  String _linkPlayStore = 'https://google.com'
      'details?id=com.lazaro.lzrtv';
  String _linkSite = 'https://github.io';

  List<dynamic> _futebol = [];
  List<dynamic> _tv = [];
  List<dynamic> _filmesSeries = [];
  List<dynamic> _radios = [];
  List<String> _favoritosIds = [];

  String _redeTvSelecionada = 'Todas';
  String _estadoTvSelecionado = 'Todos';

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
      final resp = await http.get(Uri.parse(kCatalogoUrl)).timeout(const Duration(seconds: 8));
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
      _radios = [
        {
          'id': 'rad_fallback_1',
          'nome': 'Rádio Jornal Recife 90.3 FM',
          'estado': 'PE',
          'estilo': 'Esportes e Notícias',
          'url': 'https://streamtheworld.com'
              'RADIOJORNAL_RECIFE_SC',
          'tags': 'radio jornal recife pernambuco futebol'
        }
      ];
    }

    await _carregarRadiosBrasil();
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _carregarRadiosBrasil() async {
    const caminho = '/json/stations/bycountrycodeexact/BR?limit=300&order=clickcount&reverse=true';
    const espelhos = [
      'https://radio-browser.info$caminho',
      'https://radio-browser.info$caminho',
      'https://radio-browser.info$caminho',
    ];
    for (final url in espelhos) {
      try {
        final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
        if (r.statusCode == 200) {
          final List lista = jsonDecode(utf8.decode(r.bodyBytes));
          for (final st in lista) {
            final streamUrl = (st['url_resolved'] ?? st['url'] ?? '').toString();
            if (streamUrl.isEmpty) continue;
            if (kIsWeb && !streamUrl.startsWith('https://')) continue;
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
    final uri = Uri.parse(
      'https://whatsapp.com'
      'send?text=${Uri.encodeComponent(mensagem)}',
    );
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
            const Text(
              'LZR TV',
              style: TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.bold, letterSpacing: 1.2),
            ),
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
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'ad_stub.dart' if (dart.library.io) 'package:google_mobile_ads/google_mobile_ads.dart';

const String kBannerPlayerId = 'ca-app-pub-3940256099942544/6300978111';

String _extrairVideoIdYoutube(String entrada) {
  final regExp = RegExp(
    r'(?:youtube\.com\/(?:[^\/]+\/.+\/|(?:v|e(?:mbed)?)\/|.*[?&]v=)|youtu\.be\/)([^"&?\/\s]{11})',
  );
  final match = regExp.firstMatch(entrada);
  if (match != null && match.groupCount >= 1) {
    return match.group(1)!;
  }
  return entrada.trim();
}

class TelaPlayer extends StatefulWidget {
  final String titulo;
  final String subtitulo;
  final String tipo;
  final String destino;
  final bool ehFilmeOuSerie;

  const TelaPlayer({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.tipo,
    required this.destino,
    this.ehFilmeOuSerie = false,
  });

  @override
  State<TelaPlayer> createState() => _TelaPlayerState();
}

class _TelaPlayerState extends State<TelaPlayer> {
  YoutubePlayerController? _ytController;
  VideoPlayerController? _videoController;
  BannerAd? _bannerPlayer;
  bool _bannerPlayerPronto = false;
  bool _erroSinal = false;
  bool _carregandoPlayer = true;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    if (!kIsWeb) {
      _bannerPlayer = BannerAd(
        adUnitId: kBannerPlayerId,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() => _bannerPlayerPronto = true);
          },
          onAdFailedToLoad: (ad, _) => ad.dispose(),
        ),
      )..load();
    }
    _iniciarPlayer();
  }

  Future<void> _iniciarPlayer() async {
    setState(() {
      _erroSinal = false;
      _carregandoPlayer = true;
    });

    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _carregandoPlayer) {
        setState(() {
          _erroSinal = true;
          _carregandoPlayer = false;
        });
      }
    });

    if (widget.tipo == 'youtube_video') {
      try {
        WakelockPlus.enable();
      } catch (_) {}
      final videoId = _extrairVideoIdYoutube(widget.destino);
      _ytController = YoutubePlayerController.fromVideoId(
        videoId: videoId,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          mute: false,
        ),
      );
      _timeoutTimer?.cancel();
      if (mounted) setState(() => _carregandoPlayer = false);
    } else {
      try {
        if (widget.tipo != 'radio') {
          try {
            WakelockPlus.enable();
          } catch (_) {}
        }
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(widget.destino),
          formatHint: (!kIsWeb && widget.destino.contains('.m3u8')) ? VideoFormatHint.hls : null,
          videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
        );
        await _videoController!.initialize();
        await _videoController!.play();
        _timeoutTimer?.cancel();
        if (mounted) {
          setState(() => _carregandoPlayer = false);
          _videoController!.addListener(() {
            if (mounted) setState(() {});
          });
        }
      } catch (_) {
        _timeoutTimer?.cancel();
        if (mounted) {
          setState(() {
            _erroSinal = true;
            _carregandoPlayer = false;
          });
        }
      }
    }
  }

  void _pularSegundos(int segundos) {
    if (_videoController == null || !_videoController!.value.isInitialized) return;
    final atual = _videoController!.value.position;
    final total = _videoController!.value.duration;
    var novo = atual + Duration(seconds: segundos);
    if (novo < Duration.zero) novo = Duration.zero;
    if (novo > total) novo = total;
    _videoController!.seekTo(novo);
  }

  Future<void> _espelharTv() async {
    if (widget.tipo == 'youtube_video') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Toque no ícone de TV (Cast) no canto superior do vídeo do YouTube para enviar à sua Smart TV.'),
        ),
      );
      return;
    }
    final uri = Uri.parse(widget.destino);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _limparRecursos() {
    _timeoutTimer?.cancel();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _ytController?.close();
    _videoController?.pause();
    _videoController?.dispose();
    _bannerPlayer?.dispose();
  }

  @override
  void dispose() {
    _limparRecursos();
    super.dispose();
  }

  String _formatarTempo(Duration d) {
    final min = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seg = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$min:$seg' : '$min:$seg';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _limparRecursos();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.titulo, style: const TextStyle(fontSize: 16)),
          actions: [
            IconButton(
              tooltip: 'Recarregar Sinal',
              icon: const Icon(Icons.refresh, color: Color(0xFFD4AF37)),
              onPressed: () {
                _videoController?.dispose();
                _videoController = null;
                _iniciarPlayer();
              },
            ),
            IconButton(
              tooltip: 'Espelhar na TV',
              icon: const Icon(Icons.cast, color: Color(0xFFD4AF37)),
              onPressed: _espelharTv,
            ),
          ],
        ),
        body: Column(
          children: [
            if (widget.tipo == 'youtube_video' && _ytController != null && !_erroSinal && !_carregandoPlayer)
              YoutubePlayer(controller: _ytController!, aspectRatio: 16 / 9)
            else
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: Colors.black,
                  child: _erroSinal
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'Atenção: O sinal desta transmissão está indisponível no momento. Este é um problema técnico da própria emissora/fonte externa, e não do aplicativo LZR TV. Tente novamente mais tarde ou escolha outro canal.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFFD4AF37), fontSize: 14),
                            ),
                          ),
                        )
                      : _carregandoPlayer
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFFD4AF37)))
                          : widget.tipo == 'radio'
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.radio, size: 64, color: Color(0xFFD4AF37)),
                                    const SizedBox(height: 8),
                                    Text(widget.titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    const Text('Tocando ao vivo (pode bloquear a tela)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                  ],
                                )
                              : (_videoController != null && _videoController!.value.isInitialized)
                                  ? VideoPlayer(_videoController!)
                                  : const SizedBox.shrink(),
                ),
              ),
            if (_videoController != null && _videoController!.value.isInitialized && !_erroSinal)
              Container(
                color: const Color(0xFF161616),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  children: [
                    if (widget.ehFilmeOuSerie)
                      Row(
                        children: [
                          Text(_formatarTempo(_videoController!.value.position), style: const TextStyle(fontSize: 12)),
                          Expanded(
                            child: Slider(
                              activeColor: const Color(0xFFD4AF37),
                              inactiveColor: Colors.grey,
                              min: 0,
                              max: _videoController!.value.duration.inSeconds.toDouble().clamp(1, double.infinity),
                              value: _videoController!.value.position.inSeconds
                                  .toDouble()
                                  .clamp(0, _videoController!.value.duration.inSeconds.toDouble().clamp(1, double.infinity)),
                              onChanged: (v) => _videoController!.seekTo(Duration(seconds: v.toInt())),
                            ),
                          ),
