import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/pp_widgets.dart';

/// Opens the signed-in user's photo over the current screen.
void showProfilePhoto(BuildContext context) => Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => const PhotoViewScreen(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));

/// The photo, large: pinch to zoom, tap or swipe down to close.
class PhotoViewScreen extends StatefulWidget {
  const PhotoViewScreen({super.key});
  @override
  State<PhotoViewScreen> createState() => _PhotoViewScreenState();
}

class _PhotoViewScreenState extends State<PhotoViewScreen> {
  final _zoom = TransformationController();

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  bool get _zoomed => _zoom.value.getMaxScaleOnAxis() > 1.05;

  @override
  Widget build(BuildContext context) {
    final api = ApiService.instance, url = api.profilePhotoUrl;
    final side = MediaQuery.sizeOf(context).width;
    return Material(
      color: Colors.transparent,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.maybePop(context),
            onVerticalDragEnd: (d) { if (!_zoomed && (d.primaryVelocity ?? 0).abs() > 300) Navigator.maybePop(context); },
            child: InteractiveViewer(
              transformationController: _zoom,
              maxScale: 4,
              child: Center(
                child: Hero(
                  tag: 'profile-photo',
                  child: url == null
                      ? UserAvatar(radius: side * 0.36)
                      : Image.network(
                          url, headers: api.imageHeaders, width: side, fit: BoxFit.contain, cacheWidth: 1080,
                          loadingBuilder: (_, child, p) => p == null ? child : SizedBox(width: side, height: side, child: Center(child: UserAvatar(radius: side * 0.36))),
                          errorBuilder: (_, __, ___) => UserAvatar(radius: side * 0.36),
                        ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Row(children: [
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.maybePop(context)),
            const SizedBox(width: 4),
            Expanded(child: Text(api.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600))),
          ]),
        ),
      ]),
    );
  }
}
