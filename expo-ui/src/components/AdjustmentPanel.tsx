import React, { useLayoutEffect, useMemo, useRef } from 'react';
import { PanResponder, Platform, Pressable, ScrollView, StyleSheet, Switch, Text, View } from 'react-native';
import { adjustmentControls, FilmAdjustments, formatAdjustment } from '../adjustments';
import { colors, mono } from '../theme';

type Control = typeof adjustmentControls[number];
type Props = {
  cameraName: string;
  values: FilmAdjustments;
  disabled: boolean;
  onChange: (key: keyof FilmAdjustments, value: number) => void;
  onReset: () => void;
  landscape?: boolean;
  settings: { frontMirror: boolean; levelEnabled: boolean; locationEnabled: boolean; autoPresetRatio: boolean };
  onToggleSetting: (key: 'frontMirror' | 'levelEnabled' | 'locationEnabled' | 'autoPresetRatio', value: boolean) => void;
};

export function AdjustmentPanel({ cameraName, values, disabled, onChange, onReset, landscape = false, settings, onToggleSetting }: Props) {
  const [tab, setTab] = React.useState<'adjust' | 'camera'>('adjust');
  return <View testID="adjustment-panel" style={[styles.panel, landscape && styles.landscapePanel]}>
    <View style={styles.segmented}>
      <Pressable onPress={() => setTab('adjust')} style={[styles.segment, tab === 'adjust' && styles.segmentActive]}><Text style={styles.segmentText}>画面调节</Text></Pressable>
      <Pressable onPress={() => setTab('camera')} style={[styles.segment, tab === 'camera' && styles.segmentActive]}><Text style={styles.segmentText}>相机设置</Text></Pressable>
    </View>
    {tab === 'adjust' ? <>
    <View style={styles.header}>
      <Text numberOfLines={1} style={styles.heading}>调节 · {cameraName}</Text>
      <Pressable accessibilityRole="button" accessibilityLabel={`重置${cameraName}的调节参数`} disabled={disabled} onPress={onReset} style={styles.reset}>
        <Text style={styles.resetText}>重置</Text>
      </Pressable>
    </View>
    {adjustmentControls.map((control) => <AdjustmentSlider key={control.key} control={control} value={values[control.key]} disabled={disabled} landscape={landscape} onChange={(value) => onChange(control.key, value)} />)}
    </> : <ScrollView style={styles.settingsScroll} contentContainerStyle={styles.settingsList} showsVerticalScrollIndicator={false}>
      <SettingRow title="前置镜像" hint="自拍画面与成片保持镜像" value={settings.frontMirror} onChange={(value) => onToggleSetting('frontMirror', value)} />
      <SettingRow title="水平仪" hint="取景器中央显示水平参考线" value={settings.levelEnabled} onChange={(value) => onToggleSetting('levelEnabled', value)} />
      <SettingRow title="位置信息" hint="拍照保存时记录拍摄地点" value={settings.locationEnabled} onChange={(value) => onToggleSetting('locationEnabled', value)} />
      <SettingRow title="跟随相机画幅" hint="切换相机时自动匹配推荐画幅" value={settings.autoPresetRatio} onChange={(value) => onToggleSetting('autoPresetRatio', value)} />
    </ScrollView>}
  </View>;
}

function SettingRow({ title, hint, value, onChange }: { title: string; hint: string; value: boolean; onChange: (value: boolean) => void }) {
  return <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingTitle}>{title}</Text><Text numberOfLines={1} style={styles.settingHint}>{hint}</Text></View><Switch value={value} onValueChange={onChange} trackColor={{ false: '#3a3d38', true: '#e8b963' }} thumbColor="#ffffff" /></View>;
}

function AdjustmentSlider({ control, value, disabled, landscape, onChange }: {
  control: Control; value: number; disabled: boolean; landscape: boolean; onChange: (value: number) => void;
}) {
  const track = useRef<React.ComponentRef<typeof View>>(null);
  const geometry = useRef({ left: 0, width: 1 });
  const latest = useRef({ value, disabled, onChange });
  useLayoutEffect(() => { latest.current = { value, disabled, onChange }; }, [value, disabled, onChange]);
  const fraction = (value - control.min) / (control.max - control.min);
  const setValue = (next: number) => {
    if (!latest.current.disabled) latest.current.onChange(Math.max(control.min, Math.min(control.max, next)));
  };
  const handlers = useRef({ setValue, control });
  useLayoutEffect(() => { handlers.current = { setValue, control }; });
  const responder = useMemo(() => {
    const update = (pageX: number) => {
      const { control: spec, setValue: change } = handlers.current;
      const progress = Math.max(0, Math.min(1, (pageX - geometry.current.left) / geometry.current.width));
      change(Number((spec.min + Math.round(progress * (spec.max - spec.min) / spec.step) * spec.step).toFixed(4)));
    };
    // create only stores these callbacks; refs are read later, during gestures.
    // eslint-disable-next-line react-hooks/refs
    return PanResponder.create({
      onStartShouldSetPanResponder: () => !latest.current.disabled,
      onMoveShouldSetPanResponder: () => !latest.current.disabled,
      onPanResponderGrant: (event) => {
        const pageX = event.nativeEvent.pageX;
        track.current?.measureInWindow((left, _top, width) => {
          geometry.current = { left, width: Math.max(1, width) };
          update(pageX);
        });
      },
      onPanResponderMove: (_event, gesture) => update(gesture.moveX),
      onPanResponderTerminationRequest: () => false,
    });
  }, []);
  const keyboard = Platform.OS === 'web' ? {
    onKeyDown: (event: Parameters<NonNullable<React.ComponentProps<typeof View>['onKeyDown']>>[0]) => {
      const key = event.nativeEvent.key;
      const direction = key === 'ArrowRight' || key === 'ArrowUp' ? 1 : key === 'ArrowLeft' || key === 'ArrowDown' ? -1 : 0;
      if (direction || key === 'Home' || key === 'End') {
        event.preventDefault();
        setValue(key === 'Home' ? control.min : key === 'End' ? control.max : value + direction * control.step);
      }
    },
  } : {};
  return <View style={[styles.row, landscape && styles.landscapeRow, disabled && { opacity: 0.4 }]}>
    <Text style={[styles.label, landscape && styles.landscapeLabel]}>{control.label}</Text>
    <View ref={track} testID={`slider-${control.key}`} accessibilityRole="adjustable" accessibilityLabel={control.label}
      accessibilityState={{ disabled }} aria-valuemin={control.min} aria-valuemax={control.max} aria-valuenow={value} aria-valuetext={formatAdjustment(control.key, value)}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={({ nativeEvent }) => setValue(value + (nativeEvent.actionName === 'increment' ? 1 : -1) * control.step)}
      focusable={!disabled} style={styles.trackTarget} {...keyboard} {...responder.panHandlers}>
      <View pointerEvents="none" style={styles.track} />
      <View pointerEvents="none" style={[styles.fill, { width: `${fraction * 100}%` }]} />
      <View pointerEvents="none" style={[styles.thumb, { left: `${fraction * 100}%` }]} />
    </View>
    <Text testID={`value-${control.key}`} style={[styles.value, landscape && styles.landscapeValue]}>{formatAdjustment(control.key, value)}</Text>
  </View>;
}

const styles = StyleSheet.create({
  panel: { paddingHorizontal: 22 },
  landscapePanel: { paddingHorizontal: 8 },
  header: { height: 28, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  segmented: { height: 28, marginBottom: 4, padding: 2, borderRadius: 15, backgroundColor: '#171917', flexDirection: 'row' },
  segment: { flex: 1, borderRadius: 13, alignItems: 'center', justifyContent: 'center' },
  segmentActive: { backgroundColor: '#30342d' },
  segmentText: { color: colors.cream, fontSize: 10, fontWeight: '600' },
  heading: { flex: 1, color: colors.muted, fontSize: 11, letterSpacing: 0.3 },
  reset: { height: 28, minWidth: 48, alignItems: 'flex-end', justifyContent: 'center' },
  resetText: { color: colors.amber, fontSize: 11, fontWeight: '600' },
  row: { height: 30, flexDirection: 'row', alignItems: 'center', gap: 12 },
  landscapeRow: { height: 27, gap: 6 },
  label: { width: 58, fontSize: 11, color: colors.cream },
  landscapeLabel: { width: 34, fontSize: 10 },
  trackTarget: { flex: 1, height: 27, justifyContent: 'center', cursor: 'pointer' },
  track: { height: 3, borderRadius: 2, backgroundColor: colors.line },
  fill: { position: 'absolute', height: 3, borderRadius: 2, backgroundColor: colors.amber },
  thumb: { position: 'absolute', width: 14, height: 14, marginLeft: -7, borderRadius: 7, backgroundColor: colors.cream },
  value: { width: 44, textAlign: 'right', fontFamily: mono, fontSize: 10, color: colors.cream },
  landscapeValue: { width: 38, fontSize: 9 },
  settingsScroll: { maxHeight: 162 },
  settingsList: { gap: 2 },
  settingRow: { minHeight: 44, flexDirection: 'row', alignItems: 'center', gap: 10 },
  settingCopy: { flex: 1, minWidth: 0 },
  settingTitle: { color: colors.cream, fontSize: 12 },
  settingHint: { color: colors.muted, fontSize: 9, marginTop: 3 },
});
