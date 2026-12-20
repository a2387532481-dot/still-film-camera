import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { FilmPreset, filmStyles, presets } from '../presets';
import { colors } from '../theme';
import { CameraGlyph } from './CameraGlyph';

export function CameraPickerModal({ visible, selected, onSelect, onClose }: {
  visible: boolean; selected: FilmPreset; onSelect: (preset: FilmPreset) => void; onClose: () => void;
}) {
  const insets = useSafeAreaInsets();
  return <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose} statusBarTranslucent supportedOrientations={['portrait', 'landscape']}>
    <View style={[styles.overlay, { paddingTop: insets.top + 12, paddingLeft: insets.left, paddingRight: insets.right }]}>
      <Pressable accessibilityRole="button" accessibilityLabel="关闭相机选择背景" onPress={onClose} style={StyleSheet.absoluteFill} />
      <View testID="camera-picker" accessibilityViewIsModal style={[styles.sheet, { paddingBottom: Math.max(16, insets.bottom) }]}>
        <View style={styles.handle} />
        <View style={styles.header}>
          <Text accessibilityRole="header" style={styles.title}>选择相机</Text>
          <Pressable accessibilityRole="button" accessibilityLabel="关闭相机选择" onPress={onClose} style={styles.close}>
            <Ionicons name="close" size={21} color={colors.muted} />
          </Pressable>
        </View>
        <ScrollView style={styles.list} contentContainerStyle={styles.listContent} showsVerticalScrollIndicator={false}>
          {presets.map((preset) => {
            const active = selected.id === preset.id;
            return <Pressable key={preset.id} accessibilityRole="button" accessibilityLabel={`选择${preset.name}，${preset.subtitle}`} accessibilityState={{ selected: active }}
              onPress={() => onSelect(preset)} style={({ pressed }) => [styles.camera, active && { borderColor: filmStyles[preset.id].accent, backgroundColor: filmStyles[preset.id].cardColor }, pressed && { opacity: 0.65 }]}>
              <View style={styles.glyph}><CameraGlyph id={preset.id} /></View>
              <View style={styles.description}>
                <Text style={styles.name}>{preset.name}</Text>
                <Text style={styles.subtitle}>{preset.subtitle}</Text>
              </View>
              {active && <Ionicons name="checkmark" size={19} color={colors.cream} />}
            </Pressable>;
          })}
        </ScrollView>
      </View>
    </View>
  </Modal>;
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end', alignItems: 'center', backgroundColor: '#00000080' },
  sheet: { width: '100%', maxWidth: 460, maxHeight: '92%', flexShrink: 1, backgroundColor: colors.background, borderTopLeftRadius: 26, borderTopRightRadius: 26, paddingHorizontal: 18, paddingTop: 10 },
  handle: { alignSelf: 'center', width: 30, height: 3, borderRadius: 2, backgroundColor: colors.line },
  header: { height: 56, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  title: { fontSize: 17, fontWeight: '600', color: colors.cream },
  close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  list: { flexShrink: 1 },
  listContent: { gap: 6 },
  camera: { height: 64, paddingHorizontal: 14, borderRadius: 16, borderWidth: 1, borderColor: 'transparent', flexDirection: 'row', alignItems: 'center', gap: 14 },
  glyph: { width: 32, alignItems: 'center' },
  description: { flex: 1, gap: 5 },
  name: { fontSize: 14, fontWeight: '600', color: colors.cream },
  subtitle: { fontSize: 11, color: colors.muted },
});
