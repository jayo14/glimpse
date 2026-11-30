import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/responsive.dart';
import '../shared/widgets/onboarding_controls.dart';
import 'providers/event_provider.dart';

class EventCreationScreen extends ConsumerStatefulWidget {
  const EventCreationScreen({super.key});

  @override
  ConsumerState<EventCreationScreen> createState() => _EventCreationScreenState();
}

class _EventCreationScreenState extends ConsumerState<EventCreationScreen> {
  int _currentStep = 0;
  final int _totalSteps = 3;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  File? _coverFile;

  Future<void> _pickCover() async {
    final file = await showModalBottomSheet<XFile>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      builder: (context) => const _CoverCameraSheet(),
    );
    if (file != null && mounted) {
      setState(() => _coverFile = File(file.path));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateEvent() async {
    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an event name')),
      );
      return;
    }

    final eventStart = _selectedDate != null && _selectedTime != null
        ? DateTime(
            _selectedDate!.year,
            _selectedDate!.month,
            _selectedDate!.day,
            _selectedTime!.hour,
            _selectedTime!.minute,
          )
        : null;

    final eventData = {
      'title': _nameController.text,
      'location': _locationController.text,
      'event_start': eventStart?.toIso8601String(),
    };

    try {
      await ref.read(eventProvider.notifier).createEvent(eventData);
      final created = ref.read(eventProvider).value;
      if (created != null && _coverFile != null) {
        try {
          await ref
              .read(eventRepositoryProvider)
              .uploadCover(created.id, _coverFile!);
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Event created, but cover upload failed: ${e.toString().replaceFirst('Exception: ', '')}',
                ),
              ),
            );
          }
        }
      }
      if (mounted) {
        context.push('/event-launch');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eventState = ref.watch(eventProvider);

    return Scaffold(
      backgroundColor: GlimpseColors.deepCharcoal,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24.w(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 20.h(context)),
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Icon(Icons.close, color: Colors.white, size: 24.sp(context)),
                  ),
                  StepIndicator(totalSteps: _totalSteps, currentStep: _currentStep),
                  SizedBox(width: 24.w(context)),
                ],
              ),
              SizedBox(height: 48.h(context)),

              if (_currentStep == 0) _buildStep1(),
              if (_currentStep == 1) _buildStep2(),
              if (_currentStep == 2) _buildStep3(),

              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_currentStep > 0)
                    GestureDetector(
                      onTap: () => setState(() => _currentStep--),
                      child: Text(
                        'Back',
                        style: TextStyle(color: GlimpseColors.coolGray, fontSize: 15.sp(context)),
                      ),
                    )
                  else
                    const SizedBox(),
                  eventState.isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : NextButton(
                          onClick: () {
                            if (_currentStep < _totalSteps - 1) {
                              setState(() => _currentStep++);
                            } else {
                              _handleCreateEvent();
                            }
                          },
                        ),
                ],
              ),
              SizedBox(height: 20.h(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'What are we\ncelebrating?',
          style: TextStyle(
            fontFamily: 'EB Garamond',
            fontSize: 40.sp(context),
            color: Colors.white,
            height: 1.1,
          ),
        ),
        SizedBox(height: 32.h(context)),
        _buildInputField('Event Name', 'e.g. Sarah & David Wedding', controller: _nameController),
        SizedBox(height: 16.h(context)),
        _buildInputField('Location', 'e.g. Paris, France', controller: _locationController),
      ],
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'When is the\nbig day?',
          style: TextStyle(
            fontFamily: 'EB Garamond',
            fontSize: 40.sp(context),
            color: Colors.white,
            height: 1.1,
          ),
        ),
        SizedBox(height: 32.h(context)),
        _buildInputField(
          'Date',
          _selectedDate == null ? 'Select Date' : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
          icon: Icons.calendar_today,
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: DateTime.now(),
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
            );
            if (date != null) setState(() => _selectedDate = date);
          },
        ),
        SizedBox(height: 16.h(context)),
        _buildInputField(
          'Time',
          _selectedTime == null ? 'Select Time' : _selectedTime!.format(context),
          icon: Icons.access_time,
          onTap: () async {
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.now(),
            );
            if (time != null) setState(() => _selectedTime = time);
          },
        ),
      ],
    );
  }

  Widget _buildStep3() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Add a cover\nphoto.',
          style: TextStyle(
            fontFamily: 'EB Garamond',
            fontSize: 40.sp(context),
            color: Colors.white,
            height: 1.1,
          ),
        ),
        SizedBox(height: 32.h(context)),
        Container(
          width: double.infinity,
          height: 200.h(context),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(24.h(context)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1), style: BorderStyle.solid),
          ),
          child: Center(
            child: _coverFile == null
                ? AddCoverButton(onClick: _pickCover)
                : GestureDetector(
                    onTap: _pickCover,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24.h(context)),
                      child: Image.file(
                        _coverFile!,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildInputField(String label, String hint, {IconData? icon, TextEditingController? controller, VoidCallback? onTap}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: GlimpseColors.coolGray, fontSize: 12.sp(context), letterSpacing: 1),
        ),
        SizedBox(height: 8.h(context)),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w(context), vertical: 14.h(context)),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12.h(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: controller != null
                      ? TextField(
                          controller: controller,
                          style: TextStyle(color: Colors.white, fontSize: 15.sp(context)),
                          decoration: InputDecoration(
                            hintText: hint,
                            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 15.sp(context)),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        )
                      : Text(
                          hint,
                          style: TextStyle(
                            color: _selectedDate != null || _selectedTime != null ? Colors.white : Colors.white.withValues(alpha: 0.3),
                            fontSize: 15.sp(context),
                          ),
                        ),
                ),
                if (icon != null) Icon(icon, color: Colors.white.withValues(alpha: 0.3), size: 18.sp(context)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Minimal camera sheet used to capture an event cover image.
class _CoverCameraSheet extends StatefulWidget {
  const _CoverCameraSheet();

  @override
  State<_CoverCameraSheet> createState() => _CoverCameraSheetState();
}

class _CoverCameraSheetState extends State<_CoverCameraSheet> {
  CameraController? _controller;
  String? _error;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _error = 'No camera found on this device.');
        return;
      }
      final controller = CameraController(
        cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (mounted) setState(() => _controller = controller);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Camera unavailable: ${e.toString()}');
      }
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      if (mounted) Navigator.of(context).pop(file);
    } catch (e) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _error = 'Could not capture photo: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Event Cover',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  : controller == null
                      ? const Center(child: CircularProgressIndicator(color: Colors.white))
                      : Center(
                          child: AspectRatio(
                            aspectRatio: controller.value.aspectRatio,
                            child: CameraPreview(controller),
                          ),
                        ),
            ),
            if (_error == null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: GestureDetector(
                  onTap: _capturing ? null : _capture,
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                    ),
                    child: _capturing
                        ? const Padding(
                            padding: EdgeInsets.all(18),
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.camera_alt, color: Colors.white, size: 28),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
