import React, { RefObject, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Image, Pressable, StyleSheet, Text, View } from 'react-native';
import { CameraType, CameraView } from 'expo-camera';
import { Ionicons } from '@expo/vector-icons';
import { AspectRatio, FilmPreset, ratioValue, samplePhoto } from '../presets';
import { colors } from '../theme';
import { FilmLook, sourceLook } from './FilmLook';
import { FilmAdjustments } from '../adjustments';
import { FlashMode } from './TopBar';

type Props = {
  preset: FilmPreset;
  adjustments: FilmAdjustments;
  ratio: AspectRatio;
  dateStamp?: string;
  facing: CameraType;
  flash: FlashMode;
  live: boolean;
  paused: boolean;
  cameraRef: RefObject<CameraView | null>;
  shutterOpacity: Animated.Value;
  onReady: () => void;
  onError: (message: string) => void;
  onPermission: () => void;
  permissionLabel: string;
  busy: boolean;
};

export function Viewfinder({ preset, adjustments, ratio, dateStamp, facing, flash, live, paused, cameraRef, shutterOpacity, onReady, onError, onPermission, permissionLabel, busy }: Props) {
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [frameWidth] = useState(() => new Animated.Value(0));
  const [frameHeight] = useState(() => new Animated.Value(0));
  const measured = useRef(false);
  useEffect(() => {
    if (!bounds.width || !bounds.height) return;
    // Measure the center zone so the dock always keeps its own space.
    const maxHeight = Math.max(1, bounds.height - 80);
    const targetWidth = Math.min(Math.max(1, bounds.width - 48), maxHeight * ratioValue(ratio));
    const duration = measured.current ? 280 : 0;
    measured.current = true;
    const animation = Animated.parallel([
      Animated.timing(frameWidth, { toValue: targetWidth, duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
      Animated.timing(frameHeight, { toValue: targetWidth / ratioValue(ratio), duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
    ]);
    animation.start();
    return () => animation.stop();
  }, [ratio, bounds, frameWidth, frameHeight]);

  return <View style={styles.container} onLayout={({ nativeEvent: { layout } }) => setBounds({ width: layout.width, height: layout.height })}>
    <View style={styles.frameStage}>
      <Animated.View testID="viewfinder-frame" accessibilityLabel={`Viewfinder ${ratio}`} style={[styles.frame, { width: frameWidth, height: frameHeight }]}>
        <View testID="source-look" style={[StyleSheet.absoluteFill, sourceLook(preset, adjustments)]}>
          <Image source={samplePhoto} style={[StyleSheet.absoluteFill, { width: '100%', height: '100%' }, facing === 'front' && { transform: [{ scaleX: -1 }] }]} resizeMode="cover" />
          {live && !paused && <CameraView key={facing} ref={cameraRef} style={StyleSheet.absoluteFill} facing={facing} flash={flash} mode="picture" mirror={facing === 'front'} mute onCameraReady={onReady} onMountError={(event) => onError(event.message)} />}
        </View>
        <FilmLook preset={preset} adjustments={adjustments} dateStamp={dateStamp} framing />
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: '#fffef7', opacity: shutterOpacity }]} />
      </Animated.View>
    </View>
    <View style={styles.permissionSlot}>
      {!live && <Pressable accessibilityRole="button" accessibilityLabel={permissionLabel} disabled={busy} onPress={onPermission} style={({ pressed }) => [styles.permissionButton, pressed && { opacity: 0.6 }]}>
        <Ionicons name="camera-outline" size={15} color={colors.muted} /><Text style={styles.permissionText}>{permissionLabel}</Text>
      </Pressable>}
    </View>
  </View>;
}

const styles = StyleSheet.create({
  container: { flex: 1, minHeight: 0 },
  frameStage: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingTop: 16 },
  frame: { borderRadius: 4, overflow: 'hidden', backgroundColor: '#303c39' },
  permissionSlot: { height: 48, alignItems: 'center', justifyContent: 'center' },
  permissionButton: { minHeight: 44, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7 },
  permissionText: { color: colors.muted, fontSize: 11 },
});
