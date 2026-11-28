import 'package:flutter/material.dart';

import 'app_theme.dart';

class WebViewport extends StatelessWidget {
  const WebViewport({super.key, required this.child});

  final Widget child;
  static const double maxWidth = 480;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(0.0, maxWidth);
        final media = MediaQuery.of(context);
        return ColoredBox(
          color: AppTheme.webBackdrop,
          child: Center(
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: MediaQuery(
                data: media.copyWith(size: Size(width, media.size.height)),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
