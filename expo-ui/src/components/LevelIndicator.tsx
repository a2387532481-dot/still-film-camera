import React, { useEffect, useRef, useState } from 'react';
import { Platform, StyleSheet, View } from 'react-native';
import { Accelerometer, DeviceMotion } from 'expo-sensors';
import * as Haptics from 'expo-haptics';

export function LevelIndicator({ enabled = true }: { enabled?: boolean }) {
  const [angle, setAngle] = useState(0);
  const smooth = useRef(0);
  const levelRef = useRef(false);

  useEffect(() => {
    if (!enabled || Platform.OS === 'web') return undefined;
    let subscription: { remove: () => void } | undefined;
    let fallback: { remove: () => void } | undefined;
    const updateFromGravity = (gx: number, gy: number) => {
      if (!Number.isFinite(gx) || !Number.isFinite(gy) || (Math.abs(gx) < 0.05 && Math.abs(gy) < 0.05)) return;
      const raw = Math.atan2(gx, -gy);
      const nearest = Math.round(raw / (Math.PI / 2)) * (Math.PI / 2);
      const deviation = raw - nearest;
      smooth.current = smooth.current * 0.8 + deviation * 0.2;
      const degrees = smooth.current * 180 / Math.PI;
      const isLevel = Math.abs(degrees) <= 1.5;
      setAngle(isLevel ? 0 : smooth.current);
      if (isLevel && !levelRef.current) void Haptics.selectionAsync().catch(() => {});
      levelRef.current = isLevel;
    };
    try {
      DeviceMotion.setUpdateInterval(1000 / 30);
      subscription = DeviceMotion.addListener((event) => {
        const gravity = event.accelerationIncludingGravity;
        if (gravity) updateFromGravity(gravity.x ?? 0, gravity.y ?? -1);
      });
    } catch {
      try {
        Accelerometer.setUpdateInterval(1000 / 30);
        fallback = Accelerometer.addListener((value) => updateFromGravity(value.x, value.y));
      } catch {
        // Sensor APIs may be unavailable in Expo web previews.
      }
    }
    return () => { subscription?.remove(); fallback?.remove(); };
  }, [enabled]);

  const degrees = angle * 180 / Math.PI;
  const isLevel = Math.abs(degrees) <= 1.5;
  const color = isLevel ? '#e8b963' : '#ffffffb8';
  return <View pointerEvents="none" style={styles.container}>
    <View style={[styles.tick, styles.left, { backgroundColor: color }]} />
    <View style={[styles.tick, styles.right, { backgroundColor: color }]} />
    <View style={[styles.bar, { backgroundColor: color, transform: [{ rotate: `${degrees}deg` }] }]} />
  </View>;
}

const styles = StyleSheet.create({
  container: { position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, alignItems: 'center', justifyContent: 'center' },
  tick: { position: 'absolute', width: 16, height: 1.5, borderRadius: 1 },
  left: { marginRight: 64 },
  right: { marginLeft: 64 },
  bar: { width: 48, height: 1.5, borderRadius: 1 },
});

export default LevelIndicator;
