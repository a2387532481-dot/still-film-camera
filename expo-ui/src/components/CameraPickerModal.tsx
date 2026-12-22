import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { FilmPreset, presets } from '../presets';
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
        <Text accessibilityRole="header" style={styles.summary}>{selected.name} · {selected.subtitle}</Text>
        <View style={styles.grid}>
          {presets.map((preset) => {
            const active = selected.id === preset.id;
            return <Pressable
              key={preset.id}
              accessibilityRole="button"
              accessibilityLabel={`选择${preset.name}，${preset.subtitle}`}
              accessibilityState={{ selected: active }}
              onPress={() => onSelect(preset)}
              style={({ pressed }) => [styles.item, pressed && { opacity: 0.7 }]}
            >
              <View style={styles.glyphWrap}><CameraGlyph id={preset.id} /></View>
              <View style={[styles.pill, active ? styles.pillActive : styles.pillIdle]}>
                <Text numberOfLines={1} style={[styles.name, active ? styles.nameActive : styles.nameIdle]}>{preset.name}</Text>
              </View>
            </Pressable>;
          })}
        </View>
        <Pressable accessibilityRole="button" accessibilityLabel="收起相机选择" onPress={onClose} style={({ pressed }) => [styles.closeCircle, pressed && { opacity: 0.7 }]}>
          <Ionicons name="chevron-down" size={20} color="#fff" />
        </Pressable>
      </View>
    </View>
  </Modal>;
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end', alignItems: 'center', backgroundColor: '#000000c2' },
  sheet: { width: '100%', maxWidth: 460, backgroundColor: '#000000', borderTopLeftRadius: 26, borderTopRightRadius: 26, borderTopWidth: 0.6, borderColor: '#2a2a2a', paddingHorizontal: 14, paddingTop: 10, alignItems: 'center' },
  handle: { width: 34, height: 4, borderRadius: 2, backgroundColor: '#484848' },
  summary: { marginTop: 16, marginBottom: 22, fontSize: 13, fontWeight: '500', color: '#a8a8a8', textAlign: 'center' },
  grid: { width: '100%', flexDirection: 'row', flexWrap: 'wrap', rowGap: 22, justifyContent: 'flex-start' },
  item: { width: '25%', alignItems: 'center', gap: 10 },
  glyphWrap: { height: 42, alignItems: 'center', justifyContent: 'center' },
  pill: { minHeight: 22, maxWidth: '94%', paddingHorizontal: 8, borderRadius: 11, borderWidth: 0.8, alignItems: 'center', justifyContent: 'center' },
  pillActive: { backgroundColor: '#ffffff', borderColor: '#ffffff' },
  pillIdle: { backgroundColor: '#141414', borderColor: '#3d3d3d' },
  name: { fontSize: 11, fontWeight: '600' },
  nameActive: { color: '#000000' },
  nameIdle: { color: '#e6e6e6' },
  closeCircle: { marginTop: 22, width: 44, height: 44, borderRadius: 22, backgroundColor: '#242424', alignItems: 'center', justifyContent: 'center' },
});
