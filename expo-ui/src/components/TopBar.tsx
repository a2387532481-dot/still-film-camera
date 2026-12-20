import React from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { AspectRatio, FilmPreset, FrameOrientation, effectiveRatioLabel } from '../presets';
import { colors, mono } from '../theme';

export type FlashMode = 'auto' | 'on' | 'off';

type Props = {
  preset: FilmPreset;
  ratio: AspectRatio;
  frameOrientation: FrameOrientation;
  flash: FlashMode;
  dateStamp: boolean;
  disabled: boolean;
  adjustmentsVisible: boolean;
  landscape?: boolean;
  onAdjust: () => void;
  onRatio: () => void;
  onRotate: () => void;
  onFlash: () => void;
  onDate: () => void;
  onFlip: () => void;
};

const flashLabel: Record<FlashMode, string> = { auto: '自动', on: '开启', off: '关闭' };

export function TopBar({ preset, ratio, frameOrientation, flash, dateStamp, disabled, adjustmentsVisible, landscape = false, onAdjust, onRatio, onRotate, onFlash, onDate, onFlip }: Props) {
  const effectiveRatio = effectiveRatioLabel(ratio, frameOrientation);
  const controls = <View style={[styles.controls, landscape && styles.landscapeControls]}>
    <Control label={effectiveRatio} accessibilityLabel={`画幅比例 ${effectiveRatio}，切换画幅比例`} onPress={onRatio} disabled={disabled} pill landscape={landscape} />
    <Control icon="sync-outline" caption="90°" accessibilityLabel="90度旋转画幅方向" onPress={onRotate} disabled={disabled || ratio === '1:1'} landscape={landscape} />
    <Control icon={flash === 'off' ? 'flash-off-outline' : 'flash-outline'} label={flashLabel[flash]} accessibilityLabel={`闪光灯${flashLabel[flash]}，切换闪光灯模式`} onPress={onFlash} disabled={disabled} active={flash !== 'off'} landscape={landscape} />
    <Control icon="calendar-outline" accessibilityLabel={preset.supportsDateStamp ? `日期水印${dateStamp ? '开启' : '关闭'}` : `${preset.name}不支持日期水印`} onPress={onDate} disabled={disabled || !preset.supportsDateStamp} active={dateStamp} toggle={dateStamp} caption="日期" landscape={landscape} />
    <Control icon="camera-reverse-outline" accessibilityLabel="翻转前后摄像头" onPress={onFlip} disabled={disabled} caption="翻转" landscape={landscape} />
    <Control icon="settings-outline" accessibilityLabel="调节相机参数" onPress={onAdjust} disabled={disabled} active={adjustmentsVisible} toggle={adjustmentsVisible} caption="调节" landscape={landscape} />
  </View>;

  if (landscape) return <View style={styles.landscapeHeader}>
    <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.75} style={styles.landscapeName}>{preset.name}</Text>
    {controls}
  </View>;

  return <View style={styles.header}>
    <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.8} style={styles.cameraName}>{preset.name}</Text>
    {controls}
  </View>;
}

function Control({ icon, label, caption, accessibilityLabel, onPress, disabled, active, toggle, pill, landscape }: {
  icon?: React.ComponentProps<typeof Ionicons>['name'];
  label?: string;
  caption?: string;
  accessibilityLabel: string;
  onPress: () => void;
  disabled: boolean;
  active?: boolean;
  toggle?: boolean;
  pill?: boolean;
  landscape: boolean;
}) {
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} accessibilityState={{ disabled, ...(toggle !== undefined ? { selected: toggle } : {}) }} disabled={disabled} onPress={onPress} style={({ pressed }) => [styles.control, landscape && styles.landscapeControl, pill && styles.pill, disabled && styles.disabled, pressed && styles.pressed]}>
    {icon && <View style={styles.iconWrap}><Ionicons name={icon} size={label ? 15 : 18} color={active ? colors.amber : colors.cream} /></View>}
    {label && <Text style={[styles.controlText, active && { color: colors.amber }]}>{label}</Text>}
    {caption && <Text numberOfLines={1} style={styles.caption}>{caption}</Text>}
    {toggle && <View style={styles.toggleDot} />}
  </Pressable>;
}

const styles = StyleSheet.create({
  header: { paddingHorizontal: 10, height: 88, flexDirection: 'column', alignItems: 'stretch', justifyContent: 'center', gap: 2 },
  cameraName: { width: '100%', height: 25, color: colors.cream, fontSize: 19, fontWeight: '700', letterSpacing: -0.6 },
  controls: { width: '100%', flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 0, overflow: 'hidden' },
  landscapeHeader: { height: 78, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 4 },
  landscapeName: { maxWidth: '100%', height: 24, color: colors.cream, fontSize: 15, fontWeight: '700', letterSpacing: -0.3 },
  landscapeControls: { width: '100%', height: 48, justifyContent: 'space-between' },
  control: { flexGrow: 1, flexShrink: 1, flexBasis: 0, minWidth: 0, height: 44, paddingHorizontal: 0, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 1, borderRadius: 12, overflow: 'hidden' },
  landscapeControl: { minWidth: 32, height: 44, paddingHorizontal: 2, flexDirection: 'column', gap: 2, borderRadius: 10 },
  pill: { minWidth: 0, backgroundColor: colors.raised, marginRight: 1 },
  controlText: { color: colors.cream, fontSize: 11, fontFamily: mono },
  caption: { color: colors.muted, fontSize: 8, lineHeight: 10 },
  iconWrap: { flexShrink: 0, alignItems: 'center', justifyContent: 'center' },
  toggleDot: { position: 'absolute', width: 3, height: 3, borderRadius: 2, right: 7, top: 6, backgroundColor: colors.amber },
  disabled: { opacity: 0.3 },
  pressed: { backgroundColor: '#3b4035' },
});
