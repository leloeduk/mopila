import 'package:material_ui/material_ui.dart';

import '../services/sound/sound.dart';

/// Tells the [ScreenMusic] widgets when their page comes into view.
final RouteObserver<ModalRoute<void>> musicRoutes = RouteObserver<ModalRoute<void>>();

/// The background music of a page: starts (cross-faded) when the page opens
/// and again when the learner comes back to it. Pages without one keep the
/// music that was playing.
class ScreenMusic extends StatefulWidget {
  const ScreenMusic(this.track, {super.key, required this.child, this.theme = false});
  final MusicTrack track;
  final Widget child;

  /// Also the Mopila song, once per launch, before [track] (the home page
  /// after signing in).
  final bool theme;

  @override
  State<ScreenMusic> createState() => _ScreenMusicState();
}

class _ScreenMusicState extends State<ScreenMusic> with RouteAware {
  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = ModalRoute.of(context);
    if (r == null || identical(r, _route)) return;
    if (_route != null) musicRoutes.unsubscribe(this);
    _route = r;
    musicRoutes.subscribe(this, r);
  }

  @override
  void dispose() {
    musicRoutes.unsubscribe(this);
    super.dispose();
  }

  void _play() {
    if (widget.theme) Sound.instance.theme();
    Sound.instance.music(widget.track);
  }

  @override
  void didPush() => _play();

  @override
  void didPopNext() => _play();

  @override
  Widget build(BuildContext context) => widget.child;
}
