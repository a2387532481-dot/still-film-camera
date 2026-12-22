import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Modal, Platform, Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { CapturedFrame, effectiveRatioLabel, formatDateStamp, ratioValue } from '../presets';
import { colors, mono } from '../theme';
import { FilmPhoto } from './FilmLook';

export type SaveStatus = 'idle' | 'saving' | 'saved' | 'denied' | 'failed';

type Props = {
  frame: CapturedFrame | null;
  visible: boolean;
  saveStatus: SaveStatus;
  onClose: () => void;
  onSave: () => void;
};

export function PreviewModal({ frame, visible, saveStatus, onClose, onSave }: Props) {
  const { width, height } = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const landscape = width > height;
  const availableWidth = width - insets.left - insets.right - (landscape ? 276 : 48);
  const availableHeight = height - insets.top - insets.bottom - (landscape ? 104 : 210);
  const aspect = frame ? ratioValue(frame.ratio, frame.frameOrientation) : 3 / 4;
  const isInstant = !!frame?.preset.hasInstantFrame;
  const rawPhotoWidth = Math.max(1, Math.min(availableWidth, 440, Math.max(80, availableHeight) * aspect));
  const photoWidth = isInstant ? Math.round(rawPhotoWidth * 0.84) : rawPhotoWidth;
  const instantSide = Math.round(photoWidth * 0.08);
  const instantBottom = Math.round((photoWidth / aspect) * 0.20);
  const saveLabel = saveStatus === 'saving' ? '正在保存…'
    : saveStatus === 'saved' ? '重新保存到相册'
    : saveStatus === 'denied' ? '检查相册权限'
    : '保存到相册';

  const saveButton = frame ? <Pressable testID="save-to-library" accessibilityRole="button" accessibilityLabel={saveLabel} disabled={saveStatus === 'saving'} onPress={onSave} style={({ pressed }) => [styles.saveButton, saveStatus === 'saving' && styles.disabled, pressed && { opacity: 0.75 }]}>
    <Ionicons name={saveStatus === 'saved' ? 'checkmark-circle-outline' : 'download-outline'} size={18} color={colors.cream} />
    <Text numberOfLines={1} style={styles.actionText}>{saveLabel}</Text>
  </Pressable> : null;
  const backButton = <Pressable accessibilityRole="button" accessibilityLabel="返回拍摄" onPress={onClose} style={({ pressed }) => [styles.backButton, pressed && { opacity: 0.7 }]}>
    <Ionicons name="camera-outline" size={18} color={colors.cream} /><Text style={styles.actionText}>返回拍摄</Text>
  </Pressable>;

  return <Modal visible={visible} animationType="slide" onRequestClose={onClose} statusBarTranslucent>
    <SafeAreaView style={styles.safe}>
      <View style={styles.header}>
        <Text style={styles.heading}>照片预览</Text>
        <Pressable accessibilityRole="button" accessibilityLabel="关闭照片预览" onPress={onClose} style={styles.close}><Ionicons name="close" size={23} color={colors.cream} /></Pressable>
      </View>
      {frame ? <>
        <View style={[styles.content, landscape && styles.landscapeContent]}>
          <View style={isInstant ? [styles.instantPaper, { paddingTop: instantSide, paddingHorizontal: instantSide, paddingBottom: instantBottom }] : undefined}>
            <View testID="captured-frame" style={[styles.photo, isInstant && styles.instantInnerPhoto, { width: photoWidth, aspectRatio: aspect }]}>
              <FilmPhoto uri={frame.uri} preset={frame.preset} adjustments={frame.adjustments} framing={frame.framing} dateStamp={frame.dateStamp && !isInstant ? formatDateStamp(frame.capturedAt) : undefined} />
            </View>
            {isInstant && frame.dateStamp && <Text style={[styles.instantDate, { left: instantSide, bottom: Math.max(8, Math.round((instantBottom - 16) / 2)) }]}>{formatDateStamp(frame.capturedAt)}</Text>}
          </View>
          <View style={[styles.details, landscape && styles.landscapeDetails]}>
            <Text style={styles.caption}>{frame.preset.name} · {effectiveRatioLabel(frame.ratio, frame.frameOrientation)}</Text>
            {saveStatus === 'saved' && <Text style={styles.saved}>已保存到相册</Text>}
            {saveStatus === 'failed' && <Text style={styles.sample}>保存失败，请检查相册权限</Text>}
            {Platform.OS === 'web' && <Text style={styles.sample}>网页预览无法保存到设备相册</Text>}
            {landscape && <View style={styles.landscapeActions}>{saveButton}{backButton}</View>}
          </View>
        </View>
        {!landscape && <View style={styles.actions}>{saveButton}{backButton}</View>}
      </> : <>
        <View style={styles.emptyState}>
          <Ionicons name="images-outline" size={32} color={colors.muted} />
          <Text style={styles.emptyText}>暂无照片</Text>
        </View>
        <View style={styles.actions}>{backButton}</View>
      </>}
    </SafeAreaView>
  </Modal>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.background },
  header: { paddingHorizontal: 24, height: 58, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  heading: { fontSize: 18, fontWeight: '600', color: colors.cream },
  close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.raised, borderRadius: 22 },
  content: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  landscapeContent: { flexDirection: 'row', gap: 20, paddingHorizontal: 16 },
  photo: { overflow: 'hidden', borderRadius: 4 },
  instantPaper: { backgroundColor: '#f5f4ef', borderRadius: 6, position: 'relative' },
  instantInnerPhoto: { borderRadius: 1, borderWidth: 1, borderColor: 'rgba(0,0,0,0.12)' },
  instantDate: { position: 'absolute', fontFamily: mono, fontSize: 11, color: '#8a877e', letterSpacing: 1 },
  details: { alignItems: 'center', minHeight: 54 },
  landscapeDetails: { width: 204, alignItems: 'stretch', justifyContent: 'center', gap: 9 },
  caption: { marginTop: 16, fontFamily: mono, fontSize: 12, color: colors.cream, textAlign: 'center' },
  sample: { marginTop: 8, fontSize: 11, color: colors.muted, textAlign: 'center' },
  saved: { marginTop: 8, fontSize: 11, color: colors.amber, textAlign: 'center' },
  emptyState: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 },
  emptyText: { fontSize: 13, color: colors.muted },
  actions: { gap: 6, marginHorizontal: 24, marginBottom: 6 },
  landscapeActions: { gap: 8, marginTop: 8 },
  saveButton: { minHeight: 42, paddingHorizontal: 16, borderRadius: 15, backgroundColor: '#4a4938', flexDirection: 'row', justifyContent: 'center', alignItems: 'center', gap: 8 },
  backButton: { minHeight: 42, paddingHorizontal: 16, borderRadius: 15, backgroundColor: colors.raised, flexDirection: 'row', justifyContent: 'center', alignItems: 'center', gap: 8 },
  actionText: { fontWeight: '600', fontSize: 12, color: colors.cream },
  disabled: { opacity: 0.55 },
});
