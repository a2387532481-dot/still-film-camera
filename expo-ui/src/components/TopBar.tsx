import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { FilmPreset } from '../presets';
import { colors } from '../theme';

type Props = {
  preset: FilmPreset;
  dateStamp: boolean;
  disabled: boolean;
  adjustmentsVisible: boolean;
  landscape?: boolean;
  onAdjust: () => void;
  onDate: () => void;
  onFlip: () => void;
};

export function TopBar({ preset, dateStamp, disabled, adjustmentsVisible, landscape = false, onAdjust, onDate, onFlip }: Props) {
  return <View testID="top-bar" style={[styles.header, landscape && styles.railHeader]}>
    <Text style={styles.title}>FILM</Text>
    <View style={styles.controls}>
      <Control icon="calendar-outline" label={preset.supportsDateStamp ? `日期水印${dateStamp ? '开启' : '关闭'}` : `${preset.name}不支持日期水印`} onPress={onDate} disabled={disabled || !preset.supportsDateStamp} active={dateStamp} />
      <Control icon="camera-reverse-outline" label="翻转前后摄像头" onPress={onFlip} disabled={disabled} />
      <Control icon="options-outline" label="调节相机参数" onPress={onAdjust} disabled={disabled} active={adjustmentsVisible} expanded={adjustmentsVisible} />
    </View>
  </View>;
}

function Control({ icon, label, onPress, disabled, active, expanded }: {
  icon: React.ComponentProps<typeof Ionicons>['name']; label: string; onPress: () => void;
  disabled: boolean; active?: boolean; expanded?: boolean;
}) {
  return <Pressable accessibilityRole="button" accessibilityLabel={label} aria-expanded={expanded} accessibilityState={{ disabled, ...(active !== undefined ? { selected: active } : {}), ...(expanded !== undefined ? { expanded } : {}) }}
    disabled={disabled} onPress={onPress} style={({ pressed }) => [styles.control, disabled && { opacity: 0.3 }, pressed && { backgroundColor: colors.panel }]}>
    <Ionicons name={icon} size={20} color={active ? colors.cream : colors.muted} />
    {active && <View style={styles.dot} />}
  </Pressable>;
}

const styles = StyleSheet.create({
  header: { height: 54, paddingHorizontal: 20, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  railHeader: { paddingHorizontal: 8 },
  title: { color: colors.muted, fontSize: 10, letterSpacing: 2 },
  controls: { flexDirection: 'row', gap: 2 },
  control: { width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center' },
  dot: { position: 'absolute', bottom: 5, width: 3, height: 3, borderRadius: 2, backgroundColor: colors.amber },
});
