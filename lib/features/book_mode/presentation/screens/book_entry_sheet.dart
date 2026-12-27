import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../../../../core/auth/session_identity.dart';
import '../../../../core/config/app_config.dart';
import '../../../../shared/i18n/vi_strings.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../../album/domain/entities/album.dart';
import '../../domain/entities/book_state.dart';

/// User configuration captured only after explicitly tapping "Mở album cùng nhau".
class BookEntryConfig {
  const BookEntryConfig({
    required this.mode,
    required this.identity,
    required this.side,
    required this.bleRole,
    required this.pairCode,
    required this.photoCount,
    this.requireQaPeerConsent = false,
  });

  final BookSessionMode mode;
  final PocDeviceIdentity identity;
  final BookPageSide side;
  final NearbyBookRole bleRole;
  final String pairCode;
  final int photoCount;
  final bool requireQaPeerConsent;
}

class BookEntrySheet extends StatefulWidget {
  const BookEntrySheet({
    super.key,
    required this.album,
    this.defaultPhotoCount = AppConfig.maxBookSessionPhotos,
  });

  final SharedAlbum album;
  final int defaultPhotoCount;

  @override
  State<BookEntrySheet> createState() => _BookEntrySheetState();
}

class _BookEntrySheetState extends State<BookEntrySheet> {
  BookSessionMode _mode = BookSessionMode.realBle;
  bool _isPersonA = true;
  BookPageSide _side = BookPageSide.left;
  NearbyBookRole _bleRole = NearbyBookRole.peripheral;
  late int _photoCount;
  late final TextEditingController _pairCodeController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final maxAllowed = widget.album.photos.length < AppConfig.maxBookSessionPhotos
        ? widget.album.photos.length
        : AppConfig.maxBookSessionPhotos;
    _photoCount = widget.defaultPhotoCount.clamp(1, maxAllowed > 0 ? maxAllowed : 1);
    _pairCodeController = TextEditingController(text: 'PAIR26');
  }

  @override
  void dispose() {
    _pairCodeController.dispose();
    super.dispose();
  }

  void _selectPerson(bool isA) {
    setState(() {
      _isPersonA = isA;
      _side = isA ? BookPageSide.left : BookPageSide.right;
      _bleRole = isA ? NearbyBookRole.peripheral : NearbyBookRole.central;
    });
  }

  void _submit() {
    final code = _pairCodeController.text.trim().toUpperCase();
    if (_mode == BookSessionMode.realBle && code.length < 4) {
      setState(() {
        _validationError =
            'Vui lòng nhập mã cặp ít nhất 4 ký tự (cả hai máy nhập giống nhau).';
      });
      return;
    }
    final identity = _isPersonA
        ? PocDeviceIdentity(
            userId: 'poc_user_a',
            deviceId: 'poc_device_a',
            displayLabel: 'An (Máy A)',
            coupleId: widget.album.coupleId,
            membershipVersion: widget.album.membershipVersion,
          )
        : PocDeviceIdentity(
            userId: 'poc_user_b',
            deviceId: 'poc_device_b',
            displayLabel: 'Minh (Máy B)',
            coupleId: widget.album.coupleId,
            membershipVersion: widget.album.membershipVersion,
          );

    Navigator.of(context).pop(
      BookEntryConfig(
        mode: _mode,
        identity: identity,
        side: _side,
        bleRole: _bleRole,
        pairCode: code.isEmpty ? 'PAIR26' : code,
        photoCount: _photoCount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxAllowed = widget.album.photos.length < AppConfig.maxBookSessionPhotos
        ? widget.album.photos.length
        : AppConfig.maxBookSessionPhotos;
    final oddOption =
        maxAllowed >= 29 ? 29 : (maxAllowed.isOdd ? maxAllowed : maxAllowed - 1);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    ViStrings.openBookTogether,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AlbumTheme.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng hộp thoại',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Cả hai người trên hai điện thoại đều phải chủ động bấm mở. Quyền Bluetooth chỉ được xin khi bắt đầu ghép 2 máy thật.',
              style: TextStyle(
                fontSize: 13,
                color: AlbumTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '1. Chọn chế độ',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<BookSessionMode>(
              key: const Key('book_mode_selector'),
              segments: const [
                ButtonSegment(
                  value: BookSessionMode.realBle,
                  icon: Icon(Icons.bluetooth_searching),
                  label: Text('2 máy thật (BLE)'),
                ),
                ButtonSegment(
                  value: BookSessionMode.singleDeviceSimulation,
                  icon: Icon(Icons.auto_stories_outlined),
                  label: Text('Mô phỏng 1 máy'),
                ),
              ],
              selected: <BookSessionMode>{_mode},
              onSelectionChanged: (set) => setState(() => _mode = set.first),
            ),
            if (_mode == BookSessionMode.singleDeviceSimulation) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AlbumTheme.amberSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AlbumTheme.amberGold.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: AlbumTheme.amberGold),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${ViStrings.simulationBanner}. Dùng để kiểm tra giao diện và luồng lật trang.',
                        style: TextStyle(fontSize: 12.5, color: AlbumTheme.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_mode == BookSessionMode.realBle) ...[
              const Text(
                '2. Thiết bị này là',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('An (Máy A)'),
                      selected: _isPersonA,
                      onSelected: (_) => _selectPerson(true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Minh (Máy B)'),
                      selected: !_isPersonA,
                      onSelected: (_) => _selectPerson(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                '3. Vai trò Bluetooth (1 máy Phát, 1 máy Quét)',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Phát tín hiệu'),
                      selected: _bleRole == NearbyBookRole.peripheral,
                      onSelected: (_) =>
                          setState(() => _bleRole = NearbyBookRole.peripheral),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Quét tìm máy'),
                      selected: _bleRole == NearbyBookRole.central,
                      onSelected: (_) =>
                          setState(() => _bleRole = NearbyBookRole.central),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('pair_code_input'),
                controller: _pairCodeController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Mã cặp một lần (không phát công khai)',
                  hintText: 'VD: PAIR26',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  errorText: _validationError,
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'Vị trí màn hình cuốn sách',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<BookPageSide>(
              segments: const [
                ButtonSegment(
                  value: BookPageSide.left,
                  label: Text('Trang trái'),
                  icon: Icon(Icons.menu_book_outlined),
                ),
                ButtonSegment(
                  value: BookPageSide.right,
                  label: Text('Trang phải'),
                  icon: Icon(Icons.auto_stories),
                ),
              ],
              selected: <BookPageSide>{_side},
              onSelectionChanged: (set) => setState(() => _side = set.first),
            ),
            const SizedBox(height: 14),
            const Text(
              'Số ảnh cho phiên đọc này (tối đa 30 ảnh)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (maxAllowed > 0)
                  ChoiceChip(
                    label: Text('$maxAllowed ảnh (tối đa)'),
                    selected: _photoCount == maxAllowed,
                    onSelected: (_) => setState(() => _photoCount = maxAllowed),
                  ),
                if (oddOption > 1 && oddOption != maxAllowed)
                  ChoiceChip(
                    label: Text('$oddOption ảnh (số lẻ)'),
                    selected: _photoCount == oddOption,
                    onSelected: (_) => setState(() => _photoCount = oddOption),
                  ),
                if (maxAllowed >= 5)
                  ChoiceChip(
                    label: const Text('5 ảnh (test nhanh)'),
                    selected: _photoCount == 5,
                    onSelected: (_) => setState(() => _photoCount = 5),
                  ),
                if (maxAllowed >= 1 && maxAllowed != 1)
                  ChoiceChip(
                    label: const Text('1 ảnh (biên lẻ)'),
                    selected: _photoCount == 1,
                    onSelected: (_) => setState(() => _photoCount = 1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '${ViStrings.pocAuthDisclaimer} ${ViStrings.bleProximityDisclaimer}',
              style: TextStyle(
                fontSize: 12,
                color: AlbumTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('book_entry_cancel_btn'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('book_entry_confirm_btn'),
                    onPressed: _submit,
                    icon: Icon(
                      _mode == BookSessionMode.realBle
                          ? Icons.bluetooth_connected
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      _mode == BookSessionMode.realBle
                          ? 'Bắt đầu ghép (BLE)'
                          : 'Mở Mô phỏng',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
