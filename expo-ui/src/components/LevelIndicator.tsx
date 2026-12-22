import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Accelerometer, DeviceMotion } from 'expo-sensors';
import * as Haptics from 'expo-haptics';

export function LevelIndicator({ enabled = true }: { enabled?: boolean }) {
  const { width, height } = useWindowDimensions();
  const uiLandscape = width > height;
  const uiLandscapeRef = useRef(uiLandscape);
  useLayoutEffect(() => { uiLandscapeRef.current = uiLandscape; }, [uiLandscape]);
  const [angle, setAngle] = useState(0);
  const [baseDeg, setBaseDeg] = useState(0);
  const baseAngleRef = useRef(0);
  const smooth = useRef(0);
  const levelRef = useRef(false);

  useEffect(() => {
    if (!enabled || Platform.OS === 'web') return undefined;
    let subscription: { remove: () => void } | undefined;
    let fallback: { remove: () => void } | undefined;
    const updateFromGravity = (gx: number, gy: number) => {
      if (!Number.isFinite(gx) || !Number.isFinite(gy) || Math.hypot(gx, gy) < 0.12) return;
      const raw = Math.atan2(gx, -gy);
      const uiLandscape = uiLandscapeRef.current;
      let targetBase = baseAngleRef.current;
      if (uiLandscape) {
        targetBase = 0;
      } else {
        const ax = Math.abs(gx);
        const ay = Math.abs(gy);
        if (Math.abs(targetBase) < 0.1) {
          if (ax > ay * 1.18) targetBase = gx < 0 ? Math.PI / 2 : -Math.PI / 2;
        } else if (ay > ax * 1.18) {
          targetBase = 0;
        } else if (ax > ay * 1.18) {
          targetBase = gx < 0 ? Math.PI / 2 : -Math.PI / 2;
        }
      }
      if (Math.abs(targetBase - baseAngleRef.current) > 0.01) {
        baseAngleRef.current = targetBase;
        smooth.current = 0;
        setBaseDeg(Math.round(targetBase * 180 / Math.PI));
      }
      const reference = uiLandscape ? Math.round(raw / (Math.PI / 2)) * (Math.PI / 2) : -baseAngleRef.current;
      let deviation = raw - reference;
      while (deviation > Math.PI) deviation -= 2 * Math.PI;
      while (deviation < -Math.PI) deviation += 2 * Math.PI;
      if (deviation > Math.PI / 2) deviation -= Math.PI;
      if (deviation < -Math.PI / 2) deviation += Math.PI;
      smooth.current = smooth.current * 0.55 + deviation * 0.45;
      const degrees = smooth.current * 180 / Math.PI;
      const isLevel = Math.abs(degrees) <= 1.5;
      setAngle(isLevel ? 0 : -smooth.current);
      if (isLevel && !levelRef.current) void Haptics.selectionAsync().catch(() => {});
      levelRef.current = isLevel;
    };
    try {
      DeviceMotion.setUpdateInterval(1000 / 60);
      subscription = DeviceMotion.addListener((event) => {
        const gravity = event.accelerationIncludingGravity;
        if (gravity) updateFromGravity(gravity.x ?? 0, gravity.y ?? -1);
      });
    } catch {
      try {
        Accelerometer.setUpdateInterval(1000 / 60);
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
    <View style={[styles.pivot, { transform: [{ rotate: `${baseDeg}deg` }] }]}>
      <View style={[styles.tick, styles.left, { backgroundColor: color }]} />
      <View style={[styles.tick, styles.right, { backgroundColor: color }]} />
      <View style={[styles.bar, { backgroundColor: color, transform: [{ rotate: `${degrees}deg` }] }]} />
    </View>
  </View>;
}

const styles = StyleSheet.create({
  container: { position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, alignItems: 'center', justifyContent: 'center' },
  pivot: { width: 104, height: 104, alignItems: 'center', justifyContent: 'center' },
  tick: { position: 'absolute', width: 16, height: 1.5, borderRadius: 1 },
  left: { left: 8 },
  right: { right: 8 },
  bar: { width: 48, height: 1.5, borderRadius: 1 },
});

export default LevelIndicator;
