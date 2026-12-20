import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { AspectRatio, FrameOrientation, effectiveRatioLabel } from '../presets';
import { colors, mono } from '../theme';

export type FlashMode = 'auto' | 'on' | 'off';
const flashLabels: Record<FlashMode, string> = { auto: '自动', on: '开启', off: '关闭' };

export function LowerToolStrip({ ratio, frameOrientation, flash, disabled, onRatio, onRotate, onFlash }: {
  ratio: AspectRatio; frameOrientation: FrameOrientation; flash: FlashMode; disabled: boolean;
  onRatio: () => void; onRotate: () => void; onFlash: () => void;
}) {
  const label = effectiveRatioLabel(ratio, frameOrientation);
  return <View testID="lower-tool-strip" style={styles.strip}>
    <Tool label={label} accessibilityLabel={`画幅比例 ${label}，切换画幅比例`} onPress={onRatio} disabled={disabled} />
    <View style={styles.divider} />
    <Tool icon="sync-outline" label="90°" accessibilityLabel="90度旋转画幅方向" onPress={onRotate} disabled={disabled || ratio === '1:1'} />
    <View style={styles.divider} />
    <Tool icon={flash === 'off' ? 'flash-off-outline' : 'flash-outline'} label={flashLabels[flash]} accessibilityLabel={`闪光灯${flashLabels[flash]}，切换闪光灯模式`} onPress={onFlash} disabled={disabled} />
  </View>;
}

function Tool({ icon, label, accessibilityLabel, onPress, disabled }: {
  icon?: React.ComponentProps<typeof Ionicons>['name']; label: string; accessibilityLabel: string; onPress: () => void; disabled: boolean;
}) {
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} accessibilityState={{ disabled }} onPress={onPress} disabled={disabled}
    style={({ pressed }) => [styles.tool, disabled && { opacity: 0.28 }, pressed && { opacity: 0.55 }]}>
    {icon && <Ionicons name={icon} size={15} color={colors.cream} />}
    <Text style={styles.label}>{label}</Text>
  </Pressable>;
}

const styles = StyleSheet.create({
  strip: { height: 48, marginHorizontal: 12, borderRadius: 24, backgroundColor: colors.panel, flexDirection: 'row', alignItems: 'center' },
  tool: { flex: 1, minWidth: 0, height: 48, flexDirection: 'row', gap: 5, alignItems: 'center', justifyContent: 'center' },
  label: { fontFamily: mono, fontSize: 11, color: colors.cream },
  divider: { height: 12, width: StyleSheet.hairlineWidth, backgroundColor: colors.line },
});
