import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'ad_stub.dart' if (dart.library.io) 'package:google_mobile_ads/google_mobile_ads.dart';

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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LzrTvApp());
  if (!kIsWeb) {
    try {
      MobileAds.instance.initialize();
    } catch (_) {}
  }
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

String extrairVideoIdYoutube(String entrada) {
  final regExp = RegExp(
    r'(?:youtube\.com\/(?:[^\/]+\/.+\/|(?:v|e(?:mbed)?)\/|.*[?&]v=)|youtu\.be\/)([^"&?\/\s]{11})',
  );
  final match = regExp.firstMatch(entrada);
  if (match != null && match.groupCount >= 1) {
    return match.group(1)!;
  }
  return entrada.trim();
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
          {'limit': '5000', 'order': 'clickcount', 'reverse': 'true', 'hidebroken': 'true'},
        );
        final r = await http.get(uri).timeout(const Duration(seconds: 8));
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

  Future<void> _abrirComRegraDeAnuncio({
    required String sessaoId,
    required String titulo,
    required String subtitulo,
    required String tipo,
    required String destino,
    bool ehFilmeOuSerie = false,
  }) async {
    Future<void> irParaDestino() async {
      if (tipo == 'externo') {
        final uri = Uri.parse(destino);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
      if (!mounted) return;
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
          irParaDestino();
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          _carregarIntersticial();
          irParaDestino();
        },
      );
      _interstitialAd!.show();
    } else {
      _itensLiberadosNaSessao.add(sessaoId);
      await irParaDestino();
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
                      child: Text('Compartilhar para Play Store', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    onPressed: () => _compartilharWhatsApp(
                      'Assista Futebol ao vivo, TV Aberta, Filmes Dublados e Rádios de graça no LZR TV! Baixe na Play Store: $_linkPlayStore',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF121212),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.phone_iphone, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compartilhar para Site', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    onPressed: () => _compartilharWhatsApp(
                      'Assista Futebol ao vivo, TV Aberta, Filmes Dublados e Rádios de graça no LZR TV direto pelo navegador: $_linkSite',
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: TextField(
              controller: _buscaController,
              onChanged: (valor) => setState(() => _termoBusca = normalizarTexto(valor)),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Pesquisar time, canal, filme dublado ou rádio...',
                hintStyle: const TextStyle(color: Colors.grey),
                prefixIcon: const Icon(Icons.search, color: Color(0xFFD4AF37)),
                suffixIcon: _termoBusca.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.grey),
                        onPressed: () {
                          _buscaController.clear();
                          setState(() => _termoBusca = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF161616),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFD4AF37), width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFFFD700), width: 1.8),
                ),
              ),
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFD4AF37)))
                : _construirAbaAtual(),
          ),
          if (_bannerPronto && _bannerPrincipal != null && !kIsWeb)
            Container(
              color: const Color(0xFF0A0A0A),
              width: _bannerPrincipal!.size.width.toDouble(),
              height: _bannerPrincipal!.size.height.toDouble(),
              child: AdWidget(ad: _bannerPrincipal!),
            ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _abaAtual,
        onTap: (idx) => setState(() => _abaAtual = idx),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.sports_soccer), label: 'Futebol'),
          BottomNavigationBarItem(icon: Icon(Icons.tv), label: 'TV'),
          BottomNavigationBarItem(icon: Icon(Icons.movie), label: 'Filmes & Séries'),
          BottomNavigationBarItem(icon: Icon(Icons.radio), label: 'Rádio'),
        ],
      ),
    );
  }
  bool _combinaBusca(Map<String, dynamic> item) {
    if (_termoBusca.isEmpty) return true;
    final texto = normalizarTexto(
      '${item['times'] ?? ''} ${item['campeonato'] ?? ''} ${item['nome'] ?? ''} ${item['rede'] ?? ''} ${item['estado'] ?? ''} ${item['titulo'] ?? ''} ${item['genero'] ?? ''} ${item['estilo'] ?? ''} ${item['tags'] ?? ''}',
    );
    return _termoBusca.split(' ').where((p) => p.isNotEmpty).every((p) => texto.contains(p));
  }

  Widget _construirAbaAtual() {
    if (_abaAtual == 0) return _listaFutebol();
    if (_abaAtual == 1) return _listaTv();
    if (_abaAtual == 2) return _listaFilmesSeries();
    return _listaRadios();
  }

  Widget _listaFutebol() {
    final filtrados = _futebol.where((e) => _combinaBusca(e)).toList();
    if (filtrados.isEmpty) {
      return const Center(child: Text('Nenhuma partida encontrada.', style: TextStyle(color: Colors.grey)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: filtrados.length,
      itemBuilder: (_, i) {
        final item = filtrados[i];
        return _cartaoPadrao(
          icone: Icons.sports_soccer,
          titulo: item['times'] ?? '',
          subtitulo: '${item['campeonato'] ?? ''} • ${item['data_hora'] ?? ''}',
          onTap: () => _abrirComRegraDeAnuncio(
            sessaoId: item['id'] ?? 'fut_$i',
            titulo: item['times'] ?? 'Futebol Ao Vivo',
            subtitulo: '${item['campeonato'] ?? ''} • ${item['data_hora'] ?? ''}',
            tipo: item['tipo'] ?? 'youtube_video',
            destino: item['channel_id'] ?? item['video_id'] ?? item['url'] ?? '',
          ),
        );
      },
    );
  }

  Widget _listaTv() {
    final redes = ['Todas', 'Globo', 'Band', 'SBT', 'Record'];
    final estados = ['Todos', 'Nacional', 'PE', 'SP', 'RJ', 'BA', 'MG', 'CE', 'PR', 'RS'];
    final filtrados = _tv.where((e) {
      final okRede = _redeTvSelecionada == 'Todas' || e['rede'] == _redeTvSelecionada;
      final okEstado = _estadoTvSelecionado == 'Todos' || e['estado'] == _estadoTvSelecionado;
      return okRede && okEstado && _combinaBusca(e);
    }).toList();

    return Column(
      children: [
        _barraFiltros(redes, _redeTvSelecionada, (v) => setState(() => _redeTvSelecionada = v)),
        _barraFiltros(estados, _estadoTvSelecionado, (v) => setState(() => _estadoTvSelecionado = v)),
        Expanded(
          child: filtrados.isEmpty
              ? const Center(child: Text('Nenhum canal encontrado.', style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtrados.length,
                  itemBuilder: (_, i) {
                    final item = filtrados[i];
                    return _cartaoPadrao(
                      icone: Icons.tv,
                      titulo: item['nome'] ?? '',
                      subtitulo: '${item['rede']} • ${item['estado']}',
                      onTap: () => _abrirComRegraDeAnuncio(
                        sessaoId: item['id'] ?? 'tv_$i',
                        titulo: item['nome'] ?? 'TV Ao Vivo',
                        subtitulo: '${item['rede']} • ${item['estado']}',
                        tipo: item['tipo'] ?? 'youtube_video',
                        destino: item['channel_id'] ?? item['video_id'] ?? item['url'] ?? '',
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _barraFiltros(List<String> opcoes, String atual, Function(String) onSelect) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Row(
        children: opcoes.map((op) {
          final ativo = atual == op;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(op),
              selected: ativo,
              selectedColor: const Color(0xFFD4AF37),
              labelStyle: TextStyle(color: ativo ? Colors.black : Colors.white, fontSize: 12),
              onSelected: (_) => onSelect(op),
            ),
          );
        }).toList(),
      ),
    );
  }
  Widget _listaFilmesSeries() {
    final filtrados = _filmesSeries.where((e) => _combinaBusca(e)).toList();
    if (filtrados.isEmpty) {
      return const Center(child: Text('Nenhum filme ou série dublado encontrado.', style: TextStyle(color: Colors.grey)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: filtrados.length,
      itemBuilder: (_, i) {
        final item = filtrados[i];
        final ehSerie = item['categoria'] == 'Série';
        final capaUrl = (item['capa'] ?? '').toString();
        return Card(
          color: const Color(0xFF161616),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFD4AF37), width: 1),
          ),
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (ehSerie) {
                _mostrarEpisodiosSerie(item);
              } else {
                _abrirComRegraDeAnuncio(
                  sessaoId: item['id'] ?? 'filme_$i',
                  titulo: item['titulo'] ?? 'Filme Dublado',
                  subtitulo: item['genero'] ?? '100% Dublado',
                  tipo: item['tipo'] ?? 'youtube_video',
                  destino: item['video_id'] ?? item['url'] ?? '',
                  ehFilmeOuSerie: true,
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: capaUrl.isNotEmpty
                        ? Image.network(
                            capaUrl,
                            width: 65,
                            height: 92,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 65,
                              height: 92,
                              color: const Color(0xFF0A0A0A),
                              child: Icon(ehSerie ? Icons.video_library : Icons.movie, color: const Color(0xFFD4AF37), size: 32),
                            ),
                          )
                        : Container(
                            width: 65,
                            height: 92,
                            color: const Color(0xFF0A0A0A),
                            child: Icon(ehSerie ? Icons.video_library : Icons.movie, color: const Color(0xFFD4AF37), size: 32),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['titulo'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 6),
                        Text('${item['categoria']} • ${item['genero'] ?? 'Dublado'}', style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 12)),
                      ],
                    ),
                  ),
                  const Icon(Icons.play_circle_fill, color: Color(0xFFD4AF37), size: 34),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _mostrarEpisodiosSerie(Map<String, dynamic> serie) {
    final List episodios = serie['episodios'] ?? [];
    final String serieId = serie['id'] ?? serie['titulo'] ?? 'serie';
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161616),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: episodios.length,
        itemBuilder: (_, idx) {
          final ep = episodios[idx];
          return ListTile(
            leading: const Icon(Icons.play_arrow, color: Color(0xFFD4AF37)),
            title: Text(ep['titulo'] ?? 'Episódio ${idx + 1}', style: const TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(context);
              _abrirComRegraDeAnuncio(
                sessaoId: serieId,
                titulo: '${serie['titulo']} - ${ep['titulo']}',
                subtitulo: '100% Dublado em Português',
                tipo: ep['tipo'] ?? 'youtube_video',
                destino: ep['video_id'] ?? ep['url'] ?? '',
                ehFilmeOuSerie: true,
              );
            },
          );
        },
      ),
    );
  }

  Widget _listaRadios() {
    final filtrados = _radios.where((e) => _combinaBusca(e)).toList();
    if (filtrados.isEmpty) {
      return const Center(child: Text('Nenhuma rádio encontrada.', style: TextStyle(color: Colors.grey)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: filtrados.length,
      itemBuilder: (_, i) {
        final item = filtrados[i];
        final id = item['id'] ?? 'rad_$i';
        final fav = _favoritosIds.contains(id);
        return Card(
          color: const Color(0xFF161616),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFD4AF37), width: 1),
          ),
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF0A0A0A),
              child: Icon(Icons.radio, color: Color(0xFFD4AF37)),
            ),
            title: Text(item['nome'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${item['estado'] ?? 'BR'} • ${item['estilo'] ?? 'Ao Vivo'}', style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 12)),
            trailing: IconButton(
              icon: Icon(fav ? Icons.star : Icons.star_border, color: const Color(0xFFD4AF37)),
              onPressed: () => _alternarFavorito(id),
            ),
            onTap: () => _abrirComRegraDeAnuncio(
              sessaoId: id,
              titulo: item['nome'] ?? 'Rádio Ao Vivo',
              subtitulo: '${item['estado'] ?? 'BR'} • ${item['estilo'] ?? ''}',
              tipo: 'radio',
              destino: item['url'] ?? '',
            ),
          ),
        );
      },
    );
  }

  Widget _cartaoPadrao({
    required IconData icone,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Card(
      color: const Color(0xFF161616),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFD4AF37), width: 1),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF0A0A0A),
          child: Icon(icone, color: const Color(0xFFD4AF37)),
        ),
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitulo, style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 12)),
        trailing: const Icon(Icons.play_circle_fill, color: Color(0xFFD4AF37), size: 32),
        onTap: onTap,
      ),
    );
  }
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
  AudioPlayer? _audioPlayer;
  BannerAd? _bannerPlayer;
  bool _bannerPlayerPronto = false;
  bool _mostrarBanner7Min = true;
  bool _podeFecharBanner = false;
  bool _erroSinal = false;
  bool _carregandoPlayer = true;
  bool _radioTocando = false;
  Timer? _timeoutTimer;
  Timer? _timerCiclo7Min;
  Timer? _timerBotaoFechar;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    if (!kIsWeb) {
      _iniciarBannerPlayer();
      _iniciarCiclo7Minutos();
    }
    _iniciarPlayer();
  }

  void _iniciarBannerPlayer() {
    _bannerPlayer?.dispose();
    _bannerPlayerPronto = false;
    _bannerPlayer = BannerAd(
      adUnitId: kBannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) {
            setState(() {
              _bannerPlayerPronto = true;
              _mostrarBanner7Min = true;
              _podeFecharBanner = false;
            });
            _agendarBotaoFechar();
          }
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  void _agendarBotaoFechar() {
    _timerBotaoFechar?.cancel();
    _timerBotaoFechar = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _podeFecharBanner = true);
    });
  }

  void _iniciarCiclo7Minutos() {
    _timerCiclo7Min?.cancel();
    _timerCiclo7Min = Timer.periodic(const Duration(minutes: 7), (_) {
      if (mounted) {
        _iniciarBannerPlayer();
      }
    });
  }

  Future<void> _iniciarPlayer() async {
    setState(() {
      _erroSinal = false;
      _carregandoPlayer = true;
      _radioTocando = false;
    });

    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && _carregandoPlayer && !_radioTocando) {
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
      final videoId = extrairVideoIdYoutube(widget.destino);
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
    } else if (widget.tipo == 'youtube_channel') {
      try {
        WakelockPlus.enable();
      } catch (_) {}
      _ytController = YoutubePlayerController(
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          mute: false,
        ),
      );
      final liveUrl = Uri.https('www.youtube' '.com', '/embed/live_stream', {'channel': widget.destino, 'autoplay': '1'}).toString();
      _ytController!.loadUrl(liveUrl);
      _timeoutTimer?.cancel();
      if (mounted) setState(() => _carregandoPlayer = false);
    } else if (widget.tipo == 'radio') {
      try {
        _audioPlayer = AudioPlayer();
        _audioPlayer!.playingStream.listen((playing) {
          if (mounted && playing) {
            _timeoutTimer?.cancel();
            setState(() {
              _radioTocando = true;
              _erroSinal = false;
              _carregandoPlayer = false;
            });
          }
        });
        await _audioPlayer!.setUrl(widget.destino);
        await _audioPlayer!.play();
      } catch (_) {
        _timeoutTimer?.cancel();
        if (mounted && !_radioTocando) {
          setState(() {
            _erroSinal = true;
            _carregandoPlayer = false;
          });
        }
      }
    } else {
      try {
        try {
          WakelockPlus.enable();
        } catch (_) {}
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(widget.destino),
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
    if (widget.tipo == 'youtube_video' || widget.tipo == 'youtube_channel') {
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
    _timerCiclo7Min?.cancel();
    _timerBotaoFechar?.cancel();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _ytController?.close();
    _videoController?.pause();
    _videoController?.dispose();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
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
    final ehYoutube = widget.tipo == 'youtube_video' || widget.tipo == 'youtube_channel';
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
                _audioPlayer?.dispose();
                _audioPlayer = null;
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
            if (ehYoutube && _ytController != null && !_erroSinal && !_carregandoPlayer)
              YoutubePlayer(controller: _ytController!, aspectRatio: 16 / 9)
            else
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: Colors.black,
                  child: (_erroSinal && !_radioTocando)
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
                      : (_carregandoPlayer && !_radioTocando)
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFFD4AF37)))
                          : widget.tipo == 'radio'
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.radio, size: 64, color: Color(0xFFD4AF37)),
                                    const SizedBox(height: 8),
                                    Text(widget.titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text(
                                      _radioTocando ? 'Tocando ao vivo (pode bloquear a tela)' : 'Conectando rádio...',
                                      style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 12),
                                    ),
                                  ],
                                )
                              : (_videoController != null && _videoController!.value.isInitialized)
                                  ? VideoPlayer(_videoController!)
                                  : const SizedBox.shrink(),
                ),
              ),
            if (widget.tipo == 'radio' && _audioPlayer != null)
              Container(
                color: const Color(0xFF161616),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: Icon(
                        _radioTocando ? Icons.pause_circle_filled : Icons.play_circle_filled,
                        color: const Color(0xFFD4AF37),
                        size: 48,
                      ),
                      onPressed: () async {
                        if (_radioTocando) {
                          await _audioPlayer!.pause();
                          setState(() => _radioTocando = false);
                        } else {
                          await _audioPlayer!.play();
                          setState(() => _radioTocando = true);
                        }
                      },
                    ),
                  ],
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
                          Text(_formatarTempo(_videoController!.value.duration), style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.ehFilmeOuSerie)
                          IconButton(
                            icon: const Icon(Icons.replay_10, color: Color(0xFFD4AF37), size: 32),
                            onPressed: () => _pularSegundos(-10),
                          ),
                        const SizedBox(width: 16),
                        IconButton(
                          icon: Icon(
                            _videoController!.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                            color: const Color(0xFFD4AF37),
                            size: 46,
                          ),
                          onPressed: () {
                            setState(() {
                              _videoController!.value.isPlaying ? _videoController!.pause() : _videoController!.play();
                            });
                          },
                        ),
                        const SizedBox(width: 16),
                        if (widget.ehFilmeOuSerie)
                          IconButton(
                            icon: const Icon(Icons.forward_10, color: Color(0xFFD4AF37), size: 32),
                            onPressed: () => _pularSegundos(10),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFFD4AF37))),
                    const SizedBox(height: 6),
                    Text(widget.subtitulo, style: const TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
            ),
            if (_bannerPlayerPronto && _bannerPlayer != null && _mostrarBanner7Min && !kIsWeb)
              Align(
                alignment: Alignment.bottomRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_podeFecharBanner)
                      GestureDetector(
                        onTap: () => setState(() => _mostrarBanner7Min = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          margin: const EdgeInsets.only(bottom: 2, right: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF222222),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFD4AF37), width: 0.8),
                          ),
                          child: const Text('Fechar anúncio [X]', style: TextStyle(color: Color(0xFFD4AF37), fontSize: 11)),
                        ),
                      ),
                    SizedBox(
                      width: _bannerPlayer!.size.width.toDouble(),
                      height: _bannerPlayer!.size.height.toDouble(),
                      child: AdWidget(ad: _bannerPlayer!),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
