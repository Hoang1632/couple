import 'package:material_ui/material_ui.dart';

import '../../../app/album_app_state.dart';
import '../../../shared/theme/album_theme.dart';

/// Out-of-band QA Simulator Panel (P0.1):
/// Strictly separated from user screens so zero mock controls leak into normal app UI.
class QaControlSheet extends StatelessWidget {
  const QaControlSheet({
    super.key,
    required this.state,
  });

  final AlbumAppState state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          builder: (context, scrollController) {
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bảng điều khiển QA (Ngoài màn người dùng)',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: AlbumTheme.amberGold,
                              ),
                            ),
                            Text(
                              'Dùng để kiểm thử vai trò A/B, đồng hồ, chuỗi, Recap, BLE & Đốt album 2×2.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('qa_close_btn'),
                        tooltip: 'Đóng Bảng QA',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                    children: [
                      // 1. Device role A / B
                      const Text(
                        '1. Vai trò thiết bị đang thao tác',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<QaDeviceRole>(
                        key: const Key('qa_role_selector'),
                        segments: const [
                          ButtonSegment(
                            value: QaDeviceRole.personA,
                            label: Text('Máy A (An)'),
                          ),
                          ButtonSegment(
                            value: QaDeviceRole.personB,
                            label: Text('Máy B (Minh)'),
                          ),
                        ],
                        selected: {state.qaRole},
                        onSelectionChanged: (s) => state.setQaRole(s.first),
                      ),
                      const SizedBox(height: 16),

                      // 2. Relationship stage
                      const Text(
                        '2. Trạng thái ghép đôi',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<RelationshipStage>(
                        segments: const [
                          ButtonSegment(
                            value: RelationshipStage.single,
                            label: Text('Chưa ghép'),
                          ),
                          ButtonSegment(
                            value: RelationshipStage.invitePending,
                            label: Text('Đang mời'),
                          ),
                          ButtonSegment(
                            value: RelationshipStage.official,
                            label: Text('Chính thức'),
                          ),
                        ],
                        selected: {state.relationshipStage},
                        onSelectionChanged: (s) =>
                            state.setQaRelationshipStage(s.first),
                      ),
                      const SizedBox(height: 16),

                      // 3. System clock & Recap clamp test
                      Text(
                        '3. Đồng hồ hệ thống: ${AlbumAppState.formatDdMmYyyy(state.nowUtc)}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('qa_plus_1_day_btn'),
                            onPressed: () => state.advanceClockDays(1),
                            icon: const Icon(Icons.fast_forward_rounded, size: 18),
                            label: const Text('+1 ngày'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('qa_plus_4_days_btn'),
                            onPressed: () => state.advanceClockDays(4),
                            icon: const Icon(Icons.skip_next_rounded, size: 18),
                            label: const Text('+4 ngày (ẩn banner 72h)'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('qa_clamp_jan31_btn'),
                            onPressed: state.applyQaClampScenarioJan31ToApr30,
                            icon: const Icon(Icons.event_available_rounded, size: 18),
                            label: const Text('Test mốc 31/1 → 30/4'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('qa_partner_post_btn'),
                            onPressed: state.qaPartnerPostToday,
                            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                            label: const Text('+ Đối phương đăng ảnh hôm nay'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 4. Book Mode QA boundary & BLE controls
                      const Text(
                        '4. Book Mode QA (Biên ảnh & đồng ý/BLE giả lập)',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        key: const Key('qa_peer_book_consent_switch'),
                        contentPadding: EdgeInsets.zero,
                        value: state.qaPeerBookConsent,
                        onChanged: state.setQaPeerBookConsent,
                        title: const Text('Máy đối phương đồng ý mở Book'),
                        subtitle: const Text(
                          'Tắt = kiểm chứng chỉ 1 bên bấm thì không vào Book.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      SwitchListTile(
                        key: const Key('qa_ble_connected_switch'),
                        contentPadding: EdgeInsets.zero,
                        value: state.qaBleConnected,
                        onChanged: state.setQaBleConnected,
                        title: Text(
                          state.qaBleConnected
                              ? 'BLE giả lập: ĐANG KẾT NỐI'
                              : 'BLE giả lập: MẤT KẾT NỐI',
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Số ảnh biên thử nghiệm cho phiên Book (31 sẽ tự giới hạn 30):',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AlbumTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [0, 1, 29, 30, 31].map((n) {
                          return ChoiceChip(
                            key: Key('qa_book_count_$n'),
                            label: Text('$n ảnh'),
                            selected: state.qaBookPhotoCountCap == n,
                            onSelected: (_) => state.setQaBookPhotoCountCap(n),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),

                      // 5. Reset sample fixtures (ONLY place that restores burned album)
                      FilledButton.icon(
                        key: const Key('qa_reset_sample_btn'),
                        onPressed: () {
                          state.resetSampleDataFromQa();
                          Navigator.of(context).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Đã khôi phục toàn bộ dữ liệu mẫu ban đầu.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Khôi phục dữ liệu mẫu'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
