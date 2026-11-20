part of '../../main.dart';

class ProfileHeader extends StatefulWidget {
  const ProfileHeader({
    required this.displayName,
    required this.accountNumber,
    required this.photoController,
    super.key,
  });

  final String displayName;
  final String accountNumber;
  final ProfilePhotoController photoController;

  @override
  State<ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<ProfileHeader> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _working = false;

  @override
  void initState() {
    super.initState();
    widget.photoController.addListener(_handlePhotoChanged);
  }

  @override
  void didUpdateWidget(covariant ProfileHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoController != widget.photoController) {
      oldWidget.photoController.removeListener(_handlePhotoChanged);
      widget.photoController.addListener(_handlePhotoChanged);
    }
  }

  @override
  void dispose() {
    widget.photoController.removeListener(_handlePhotoChanged);
    super.dispose();
  }

  void _handlePhotoChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _retryPhotoLoad() async {
    try {
      await widget.photoController.load();
    } on FirebaseException catch (error) {
      _showMessage('Could not load your profile photo: ${error.message}');
    } on MissingPluginException catch (error) {
      _showMessage('Profile photos are unavailable: ${error.message}');
    } on PlatformException catch (error) {
      _showMessage('Could not load your profile photo: ${error.message}');
    } on FileSystemException catch (error) {
      _showMessage('Could not load your profile photo: ${error.message}');
    }
  }

  Future<void> _showPhotoActions() async {
    final action = await showModalBottomSheet<_ProfilePhotoAction>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4,
            AppSpacing.x1,
            AppSpacing.x4,
            AppSpacing.x4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                minVerticalPadding: AppSpacing.x2,
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take photo'),
                onTap: () =>
                    Navigator.pop(sheetContext, _ProfilePhotoAction.camera),
              ),
              ListTile(
                minVerticalPadding: AppSpacing.x2,
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () =>
                    Navigator.pop(sheetContext, _ProfilePhotoAction.gallery),
              ),
              ListTile(
                minVerticalPadding: AppSpacing.x2,
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Remove photo'),
                onTap: () =>
                    Navigator.pop(sheetContext, _ProfilePhotoAction.remove),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null) return;
    if (action == _ProfilePhotoAction.remove) {
      await _removePhoto();
    } else {
      await _pickPhoto(
        action == _ProfilePhotoAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _working = true);
    try {
      final picked = await _imagePicker.pickImage(source: source);
      if (picked == null || !mounted) return;

      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        maxWidth: 512,
        maxHeight: 512,
        compressQuality: 80,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop profile photo',
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: 'Crop profile photo',
            aspectRatioLockEnabled: true,
          ),
        ],
      );
      if (cropped == null || !mounted) return;

      await widget.photoController.savePhoto(cropped.path);
      if (!mounted) return;
      _showMessage('Profile photo updated.');
    } on FirebaseException catch (error) {
      _showMessage('Could not update your profile photo: ${error.message}');
    } on PlatformException catch (error) {
      _showMessage('Could not update your profile photo: ${error.message}');
    } on FileSystemException catch (error) {
      _showMessage('Could not save your profile photo: ${error.message}');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _working = true);
    try {
      await widget.photoController.removePhoto();
      if (!mounted) return;
      _showMessage('Profile photo removed.');
    } on FirebaseException catch (error) {
      _showMessage('Could not remove your profile photo: ${error.message}');
    } on PlatformException catch (error) {
      _showMessage('Could not remove your profile photo: ${error.message}');
    } on FileSystemException catch (error) {
      _showMessage('Could not remove your profile photo: ${error.message}');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _copyAccountNumber() {
    Clipboard.setData(ClipboardData(text: widget.accountNumber));
    _showMessage('Account ID copied.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _initials {
    final words = widget.displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .toList();
    if (words.isEmpty) return '?';
    return words.map((word) => word.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avatarRadius = AppSize.profileAvatarRadius;
    final name = widget.displayName.trim();
    final photoPath = widget.photoController.photoPath;

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Hero(
              tag: 'profile-avatar',
              child: CircleAvatar(
                key: const ValueKey('profile-avatar-image'),
                radius: avatarRadius,
                backgroundColor: scheme.primaryContainer,
                child: widget.photoController.isLoading
                    ? const SizedBox.square(
                        dimension: AppSize.mediumIcon,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : ClipOval(
                        child: AnimatedSwitcher(
                          duration: AppMotion.duration(
                            context,
                            const Duration(milliseconds: 220),
                          ),
                          child: photoPath == null
                              ? SizedBox.square(
                                  key: const ValueKey('avatar-initials'),
                                  dimension: avatarRadius * 2,
                                  child: Center(
                                    child: Text(
                                      _initials,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            color: scheme.onPrimaryContainer,
                                          ),
                                    ),
                                  ),
                                )
                              : Image.file(
                                  File(photoPath),
                                  key: ValueKey(photoPath),
                                  width: avatarRadius * 2,
                                  height: avatarRadius * 2,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Center(
                                        child: Text(
                                          _initials,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.headlineSmall,
                                        ),
                                      ),
                                ),
                        ),
                      ),
              ),
            ),
            Positioned(
              right: -AppSpacing.x1,
              bottom: -AppSpacing.x1,
              child: Semantics(
                button: true,
                label: 'Edit profile photo',
                child: GlowEffect(
                  color: scheme.primary,
                  intensity: 0.16,
                  mode: GlowMode.onPress,
                  radius: BorderRadius.circular(AppRadius.pill),
                  enabled: !_working,
                  child: IconButton.filledTonal(
                    onPressed: _working ? null : _showPhotoActions,
                    tooltip: 'Edit profile photo',
                    icon: _working
                        ? const SizedBox.square(
                            dimension: AppSize.smallIcon,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.edit_rounded),
                    constraints: const BoxConstraints.tightFor(
                      width: AppSize.touchTarget,
                      height: AppSize.touchTarget,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (widget.photoController.loadError != null)
          TextButton.icon(
            onPressed: _working ? null : _retryPhotoLoad,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry loading photo'),
          ),
        const SizedBox(height: AppSpacing.x2),
        Text(name, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.x1),
        Text(
          'Verified HSK-DATA account',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.x2),
        Semantics(
          label: 'HSK-DATA account ID ${widget.accountNumber}',
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSize.touchTarget),
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.x3,
              end: AppSpacing.x1,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.accountNumber,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                GlowEffect(
                  color: scheme.primary,
                  intensity: 0.14,
                  mode: GlowMode.onPress,
                  radius: BorderRadius.circular(AppRadius.pill),
                  child: IconButton(
                    onPressed: _copyAccountNumber,
                    tooltip: 'Copy HSK-DATA account ID',
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _ProfilePhotoAction { camera, gallery, remove }
