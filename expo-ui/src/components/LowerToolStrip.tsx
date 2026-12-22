import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { AspectRatio, FrameOrientation, effectiveRatioLabel } from '../presets';
import { colors, mono } from '../theme';

export type FlashMode = 'auto' | 'on' | 'off';
const flashLabels: Record<FlashMode, string> = { auto: '自动', on: '开启', off: '关闭' };

export function LowerToolStrip({ ratio, frameOrientation, flash, dateEnabled, disabled, onRatio, onRotate, onFlash, onDate, onFlip }: {
  ratio: AspectRatio; frameOrientation: FrameOrientation; flash: FlashMode; dateEnabled: boolean; disabled: boolean;
  onRatio: () => void; onRotate: () => void; onFlash: () => void; onDate: () => void; onFlip: () => void;
}) {
  const label = effectiveRatioLabel(ratio, frameOrientation);
  return <View testID="lower-tool-strip" style={styles.strip}>
    <Tool label={label} accessibilityLabel={`画幅比例 ${label}`} onPress={onRatio} disabled={disabled} />
    <Tool icon="sync-outline" label="90°" accessibilityLabel="旋转画幅" onPress={onRotate} disabled={disabled || ratio === '1:1'} />
    <Tool icon="calendar-outline" label="日期" accessibilityLabel="日期水印" active={dateEnabled} onPress={onDate} disabled={disabled} />
    <Tool icon={flash === 'off' ? 'flash-off-outline' : 'flash-outline'} label={flashLabels[flash]} accessibilityLabel="闪光灯" onPress={onFlash} disabled={disabled} />
    <Tool icon="camera-reverse-outline" label="翻转" accessibilityLabel="翻转镜头" onPress={onFlip} disabled={disabled} />
  </View>;
}

function Tool({ icon, label, accessibilityLabel, onPress, disabled, active = false }: {
  icon?: React.ComponentProps<typeof Ionicons>['name']; label: string; accessibilityLabel: string; onPress: () => void; disabled: boolean; active?: boolean;
}) {
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} accessibilityState={{ disabled }} onPress={onPress} disabled={disabled}
    style={({ pressed }) => [styles.tool, disabled && { opacity: 0.28 }, pressed && { opacity: 0.55 }]}>
    {icon && <Ionicons name={icon} size={19} color={active ? colors.amber : colors.cream} />}
    <Text style={[styles.label, active && { color: colors.amber }]}>{label}</Text>
  </Pressable>;
}

const styles = StyleSheet.create({
  strip: { height: 50, marginHorizontal: 12, backgroundColor: 'transparent', flexDirection: 'row', alignItems: 'center' },
  tool: { flex: 1, minWidth: 0, height: 48, flexDirection: 'column', gap: 2, alignItems: 'center', justifyContent: 'center' },
  label: { fontFamily: mono, fontSize: 9, color: colors.cream },
});
