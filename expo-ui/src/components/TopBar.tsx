import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { AspectRatio, FilmPreset } from '../presets';
import { colors, mono } from '../theme';

export type FlashMode = 'auto' | 'on' | 'off';

type Props = {
  preset: FilmPreset;
  ratio: AspectRatio;
  flash: FlashMode;
  dateStamp: boolean;
  disabled: boolean;
  adjustmentsVisible: boolean;
  onAdjust: () => void;
  onRatio: () => void;
  onFlash: () => void;
  onDate: () => void;
  onFlip: () => void;
};

export function TopBar({ preset, ratio, flash, dateStamp, disabled, adjustmentsVisible, onAdjust, onRatio, onFlash, onDate, onFlip }: Props) {
  const narrow = useWindowDimensions().width < 360;
  return <View style={styles.header}>
    <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.8} style={styles.cameraName}>{preset.name}</Text>
    <View style={styles.controls}>
      <Control label={ratio} accessibilityLabel={`Aspect ratio ${ratio}. Cycle aspect ratio`} onPress={onRatio} disabled={disabled} pill />
      <Control icon={flash === 'off' ? 'flash-off-outline' : 'flash-outline'} label={narrow ? undefined : flash.toUpperCase()} accessibilityLabel={`Flash ${flash}. Cycle flash mode`} onPress={onFlash} disabled={disabled} active={flash !== 'off'} />
      <Control icon="calendar-outline" accessibilityLabel={preset.supportsDateStamp ? `Date stamp ${dateStamp ? 'on' : 'off'}` : `Date stamp unavailable for ${preset.name}`} onPress={onDate} disabled={disabled || !preset.supportsDateStamp} active={dateStamp} toggle={dateStamp} />
      <Control icon="camera-reverse-outline" accessibilityLabel="Flip front or back camera" onPress={onFlip} disabled={disabled} />
      <Control icon="options-outline" accessibilityLabel="Adjust camera" onPress={onAdjust} disabled={disabled} active={adjustmentsVisible} toggle={adjustmentsVisible} />
    </View>
  </View>;
}

function Control({ icon, label, accessibilityLabel, onPress, disabled, active, toggle, pill }: {
  icon?: React.ComponentProps<typeof Ionicons>['name']; label?: string; accessibilityLabel: string;
  onPress: () => void; disabled: boolean; active?: boolean; toggle?: boolean; pill?: boolean;
}) {
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} accessibilityState={{ disabled, ...(toggle !== undefined ? { selected: toggle } : {}) }} disabled={disabled} onPress={onPress} style={({ pressed }) => [styles.control, pill && styles.pill, disabled && styles.disabled, pressed && styles.pressed]}>
    {icon && <Ionicons name={icon} size={label ? 15 : 20} color={active ? colors.amber : colors.cream} />}
    {label && <Text style={[styles.controlText, active && { color: colors.amber }]}>{label}</Text>}
    {toggle && <View style={styles.toggleDot} />}
  </Pressable>;
}

const styles = StyleSheet.create({
  header: { paddingHorizontal: 12, height: 64, flexDirection: 'row', alignItems: 'center', gap: 6 },
  cameraName: { flex: 1, color: colors.cream, fontSize: 19, fontWeight: '700', letterSpacing: -0.6 },
  controls: { flexDirection: 'row', alignItems: 'center', gap: 2 },
  control: { minWidth: 40, height: 44, paddingHorizontal: 5, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 3, borderRadius: 14 },
  pill: { minWidth: 49, backgroundColor: colors.raised, marginRight: 3 },
  controlText: { color: colors.cream, fontSize: 10, fontFamily: mono },
  toggleDot: { position: 'absolute', width: 3, height: 3, borderRadius: 2, right: 9, top: 8, backgroundColor: colors.amber },
  disabled: { opacity: 0.3 },
  pressed: { backgroundColor: '#3b4035' },
});
