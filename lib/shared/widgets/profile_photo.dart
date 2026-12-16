import 'package:flutter/material.dart';
import 'package:sirati/shared/services/avatar_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';

/// The user's round profile photo, or a user icon on [background] while
/// there is none or it cannot be loaded. A Premium account gets a subtle gold
/// ring without overlaying a checkmark badge on the photo.
class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({
    super.key,
    required this.url,
    required this.name,
    required this.size,
    this.background,
    this.foreground,
    this.premium = false,
  });

  final String? url;
  final String name;
  final double size;
  final Color? background;
  final Color? foreground;

  /// Shows the Premium gold ring around the avatar.
  final bool premium;

  static const imageKey = ValueKey('profile-photo-image');
  static const premiumRingKey = ValueKey('profile-photo-premium-ring');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        color: background ?? c.primary,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          Icons.person_rounded,
          size: size * .54,
          color: foreground ?? c.onPrimary,
        ),
      ),
    );
    final link = url?.trim();
    final photo = SizedBox.square(
      dimension: size,
      child: link == null || link.isEmpty
          ? fallback
          : ClipOval(
              child: Image(
                image: AvatarCache.instance.providerFor(link),
                key: imageKey,
                fit: BoxFit.cover,
                width: size,
                height: size,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => fallback,
                frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
                    wasSynchronouslyLoaded || frame != null ? child : fallback,
              ),
            ),
    );
    if (!premium) return photo;

    final ring = (size * .04).clamp(2.0, 4.0);
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        key: premiumRingKey,
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.amberAccent, width: ring),
        ),
        child: photo,
      ),
    );
  }
}
