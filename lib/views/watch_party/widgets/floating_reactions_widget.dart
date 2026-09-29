import 'dart:math';
import 'package:flutter/material.dart';

class FloatingReactionsWidget extends StatefulWidget {
  final List<String> reactions;

  const FloatingReactionsWidget({super.key, required this.reactions});

  @override
  State<FloatingReactionsWidget> createState() => _FloatingReactionsWidgetState();
}

class _FloatingReactionsWidgetState extends State<FloatingReactionsWidget> {
  final List<_ParticleItem> _particles = [];
  final Random _random = Random();

  @override
  void didUpdateWidget(covariant FloatingReactionsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reactions.length > oldWidget.reactions.length) {
      final newEmoji = widget.reactions.last;
      _spawnParticle(newEmoji);
      // Spawn extra mini particles for intense burst effect
      if (_random.nextBool()) {
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _spawnParticle(newEmoji);
        });
      }
    }
  }

  void _spawnParticle(String emoji) {
    final particle = _ParticleItem(
      id: UniqueKey().toString(),
      emoji: emoji,
      startX: 0.65 + (_random.nextDouble() * 0.25), // Bottom right cluster
      speed: 0.7 + (_random.nextDouble() * 0.5),
      sway: (_random.nextDouble() - 0.5) * 80,
      scaleMultiplier: 0.9 + (_random.nextDouble() * 0.4),
    );
    setState(() {
      _particles.add(particle);
    });
  }

  void _removeParticle(String id) {
    if (mounted) {
      setState(() {
        _particles.removeWhere((p) => p.id == id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: _particles.map((particle) {
          return _FloatingParticle(
            key: ValueKey(particle.id),
            particle: particle,
            onComplete: () => _removeParticle(particle.id),
          );
        }).toList(),
      ),
    );
  }
}

class _ParticleItem {
  final String id;
  final String emoji;
  final double startX;
  final double speed;
  final double sway;
  final double scaleMultiplier;

  _ParticleItem({
    required this.id,
    required this.emoji,
    required this.startX,
    required this.speed,
    required this.sway,
    required this.scaleMultiplier,
  });
}

class _FloatingParticle extends StatefulWidget {
  final _ParticleItem particle;
  final VoidCallback onComplete;

  const _FloatingParticle({
    super.key,
    required this.particle,
    required this.onComplete,
  });

  @override
  State<_FloatingParticle> createState() => _FloatingParticleState();
}

class _FloatingParticleState extends State<_FloatingParticle> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _yAnim;
  late Animation<double> _opacityAnim;
  late Animation<double> _scaleAnim;
  late Animation<double> _rotationAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (2200 / widget.particle.speed).round()),
    );

    _yAnim = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutQuad),
    );

    _opacityAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 1.0), weight: 15),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.0), weight: 55),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(_controller);

    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.3, end: 1.4 * widget.particle.scaleMultiplier), weight: 20),
      TweenSequenceItem(tween: Tween<double>(begin: 1.4 * widget.particle.scaleMultiplier, end: 1.0 * widget.particle.scaleMultiplier), weight: 25),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0 * widget.particle.scaleMultiplier, end: 0.9 * widget.particle.scaleMultiplier), weight: 55),
    ]).animate(_controller);

    _rotationAnim = Tween<double>(
      begin: -0.15,
      end: 0.15,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine));

    _controller.forward().then((_) => widget.onComplete());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final size = MediaQuery.of(context).size;
        final currentY = _yAnim.value * (size.height * 0.65);
        final currentX = (widget.particle.startX * size.width) +
            (sin(_controller.value * pi * 3) * widget.particle.sway);

        return Positioned(
          left: currentX,
          bottom: currentY,
          child: Opacity(
            opacity: _opacityAnim.value.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: _rotationAnim.value,
              child: Transform.scale(
                scale: _scaleAnim.value,
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    widget.particle.emoji,
                    style: const TextStyle(fontSize: 34),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
