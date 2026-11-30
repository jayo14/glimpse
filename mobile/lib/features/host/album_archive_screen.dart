import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/responsive.dart';
import 'models/event_model.dart';
import 'providers/event_provider.dart';

class AlbumArchiveScreen extends ConsumerStatefulWidget {
  const AlbumArchiveScreen({super.key});

  @override
  ConsumerState<AlbumArchiveScreen> createState() => _AlbumArchiveScreenState();
}

class _AlbumArchiveScreenState extends ConsumerState<AlbumArchiveScreen> {
  List<EventModel>? _events;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final events = await ref.read(eventsProvider.notifier).load();
      if (mounted) {
        setState(() {
          _events = events ?? [];
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  void _openEvent(EventModel event) {
    ref.read(eventProvider.notifier).setEvent(event);
    context.push('/photographer-dashboard');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GlimpseColors.deepCharcoal,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32.w(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: GlimpseColors.coolGray, fontSize: 13.sp(context)),
              ),
              SizedBox(height: 16.h(context)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final events = _events ?? [];
    if (events.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32.w(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_library_outlined, color: Colors.white.withValues(alpha: 0.2), size: 48),
              SizedBox(height: 16.h(context)),
              Text(
                'No events yet. Create one to start your archive.',
                textAlign: TextAlign.center,
                style: TextStyle(color: GlimpseColors.coolGray, fontSize: 14.sp(context)),
              ),
              SizedBox(height: 20.h(context)),
              TextButton(
                onPressed: () => context.push('/event-creation'),
                child: const Text('Create an event'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.symmetric(horizontal: 20.w(context)),
        children: [
          SizedBox(height: 24.h(context)),
          Text(
            'Past Events',
            style: TextStyle(
              fontFamily: 'EB Garamond',
              fontSize: 34.sp(context),
              color: Colors.white,
              letterSpacing: -0.02 * 34,
            ),
          ),
          SizedBox(height: 8.h(context)),
          Text(
            'Your collection of digital memory books.',
            style: TextStyle(color: GlimpseColors.coolGray, fontSize: 14.sp(context)),
          ),
          SizedBox(height: 28.h(context)),
          ...events.map((event) {
            final date = event.eventStart ?? event.createdAt;
            final subtitle =
                '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} · ${event.photoCount} photos';
            return Padding(
              padding: EdgeInsets.only(bottom: 16.h(context)),
              child: _buildAlbumItem(
                context,
                event.title,
                subtitle,
                event.coverUrl ??
                    'https://images.unsplash.com/photo-1511795409834-ef04bbd61622?w=400',
                () => _openEvent(event),
              ),
            );
          }),
          SizedBox(height: 24.h(context)),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w(context), vertical: 10.h(context)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: () => context.pop(),
            child: Container(
              width: 36.w(context),
              height: 36.w(context),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
              ),
              child: const Icon(Icons.chevron_left, color: Colors.white, size: 18),
            ),
          ),
          const SizedBox(),
        ],
      ),
    );
  }

  Widget _buildAlbumItem(
    BuildContext context,
    String title,
    String subtitle,
    String imageUrl,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => Container(
                  color: Colors.black26,
                  child: const Center(
                    child: Icon(Icons.image_outlined, color: Colors.white10),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18.sp(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4.h(context)),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: GlimpseColors.coolGray,
                            fontSize: 13.sp(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: Colors.white.withValues(alpha: 0.3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
