import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Modal, Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { CapturedFrame, formatDateStamp, ratioValue } from '../presets';
import { colors, mono } from '../theme';
import { FilmPhoto } from './FilmLook';

export function PreviewModal({ frame, visible, onClose }: { frame: CapturedFrame; visible: boolean; onClose: () => void }) {
  const { width, height } = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const photoWidth = Math.max(1, Math.min(width - insets.left - insets.right - 48, 440, Math.max(1, height - insets.top - insets.bottom - 220) * ratioValue(frame.ratio)));
  return <Modal visible={visible} animationType="slide" onRequestClose={onClose} statusBarTranslucent>
    <SafeAreaView style={styles.safe}>
      <View style={styles.header}>
        <Text style={styles.heading}>Latest frame</Text>
        <Pressable accessibilityRole="button" accessibilityLabel="Close photo preview" onPress={onClose} style={styles.close}><Ionicons name="close" size={23} color={colors.cream} /></Pressable>
      </View>
      <View style={styles.content}>
        <View testID="captured-frame" style={[styles.photo, { width: photoWidth, aspectRatio: ratioValue(frame.ratio) }]}>
          <FilmPhoto uri={frame.uri} preset={frame.preset} adjustments={frame.adjustments} dateStamp={frame.dateStamp ? formatDateStamp(frame.capturedAt) : undefined} />
        </View>
        <Text style={styles.caption}>{frame.preset.name} ? {frame.ratio}</Text>
        {frame.isMock && <Text style={styles.sample}>Sample capture</Text>}
      </View>
      <Pressable accessibilityRole="button" onPress={onClose} style={({ pressed }) => [styles.backButton, pressed && { opacity: 0.7 }]}>
        <Ionicons name="camera-outline" size={18} color={colors.cream} /><Text style={styles.backText}>Back to camera</Text>
      </Pressable>
    </SafeAreaView>
  </Modal>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.background },
  header: { paddingHorizontal: 24, height: 64, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  heading: { fontSize: 18, fontWeight: '600', color: colors.cream },
  close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.raised, borderRadius: 22 },
  content: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  photo: { overflow: 'hidden', borderRadius: 4 },
  caption: { marginTop: 20, fontFamily: mono, fontSize: 12, color: colors.cream },
  sample: { marginTop: 8, fontSize: 11, color: colors.muted },
  backButton: { marginHorizontal: 24, marginBottom: 18, minHeight: 48, borderRadius: 16, backgroundColor: colors.raised, flexDirection: 'row', justifyContent: 'center', alignItems: 'center', gap: 8 },
  backText: { fontWeight: '600', fontSize: 12, color: colors.cream },
});
