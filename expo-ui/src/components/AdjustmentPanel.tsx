import React, { useLayoutEffect, useMemo, useRef } from 'react';
import { PanResponder, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { adjustmentControls, FilmAdjustments, formatAdjustment } from '../adjustments';
import { colors, mono } from '../theme';

type Control = typeof adjustmentControls[number];
type Props = {
  cameraName: string;
  values: FilmAdjustments;
  disabled: boolean;
  onChange: (key: keyof FilmAdjustments, value: number) => void;
  onReset: () => void;
};

export function AdjustmentPanel({ cameraName, values, disabled, onChange, onReset }: Props) {
  return <View testID="adjustment-panel" style={styles.panel}>
    <View style={styles.header}>
      <Text numberOfLines={1} style={styles.heading}>{cameraName} / Adjust</Text>
      <Pressable accessibilityRole="button" accessibilityLabel={`Reset ${cameraName} adjustments`} disabled={disabled} onPress={onReset} style={styles.reset}>
        <Text style={styles.resetText}>Reset</Text>
      </Pressable>
    </View>
    {adjustmentControls.map((control) => <AdjustmentSlider key={control.key} control={control} value={values[control.key]} disabled={disabled} onChange={(value) => onChange(control.key, value)} />)}
  </View>;
}

function AdjustmentSlider({ control, value, disabled, onChange }: {
  control: Control; value: number; disabled: boolean; onChange: (value: number) => void;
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
  return <View style={[styles.row, disabled && { opacity: 0.4 }]}>
    <Text style={styles.label}>{control.label}</Text>
    <View ref={track} testID={`slider-${control.key}`} accessibilityRole="adjustable" accessibilityLabel={control.label}
      accessibilityState={{ disabled }} aria-valuemin={control.min} aria-valuemax={control.max} aria-valuenow={value} aria-valuetext={formatAdjustment(control.key, value)}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={({ nativeEvent }) => setValue(value + (nativeEvent.actionName === 'increment' ? 1 : -1) * control.step)}
      focusable={!disabled} style={styles.trackTarget} {...keyboard} {...responder.panHandlers}>
      <View pointerEvents="none" style={styles.track} />
      <View pointerEvents="none" style={[styles.fill, { width: `${fraction * 100}%` }]} />
      <View pointerEvents="none" style={[styles.thumb, { left: `${fraction * 100}%` }]} />
    </View>
    <Text testID={`value-${control.key}`} style={styles.value}>{formatAdjustment(control.key, value)}</Text>
  </View>;
}

const styles = StyleSheet.create({
  panel: { paddingHorizontal: 22 },
  header: { height: 36, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  heading: { flex: 1, color: colors.muted, fontSize: 11, letterSpacing: 0.3 },
  reset: { height: 36, minWidth: 48, alignItems: 'flex-end', justifyContent: 'center' },
  resetText: { color: colors.amber, fontSize: 11, fontWeight: '600' },
  row: { height: 36, flexDirection: 'row', alignItems: 'center', gap: 12 },
  label: { width: 58, fontSize: 11, color: colors.cream },
  trackTarget: { flex: 1, height: 36, justifyContent: 'center', cursor: 'pointer' },
  track: { height: 3, borderRadius: 2, backgroundColor: colors.line },
  fill: { position: 'absolute', height: 3, borderRadius: 2, backgroundColor: colors.amber },
  thumb: { position: 'absolute', width: 14, height: 14, marginLeft: -7, borderRadius: 7, backgroundColor: colors.cream },
  value: { width: 44, textAlign: 'right', fontFamily: mono, fontSize: 10, color: colors.cream },
});
