import React, { RefObject, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Animated, Easing, Pressable, StyleSheet, Text, View } from 'react-native';
import { CameraType, CameraView } from 'expo-camera';
import { Ionicons } from '@expo/vector-icons';
import { AspectRatio, FilmPreset, FrameOrientation, effectiveRatioLabel, ratioValue } from '../presets';
import { colors } from '../theme';
import { FilmLook, sourceLook } from './FilmLook';
import { FilmAdjustments } from '../adjustments';
import { FlashMode } from './LowerToolStrip';

type Props = {
  preset: FilmPreset;
  adjustments: FilmAdjustments;
  ratio: AspectRatio;
  frameOrientation: FrameOrientation;
  dateStamp?: string;
  facing: CameraType;
  flash: FlashMode;
  live: boolean;
  checkingPermission: boolean;
  paused: boolean;
  cameraRef: RefObject<CameraView | null>;
  shutterOpacity: Animated.Value;
  onReady: () => void;
  onError: (message: string) => void;
  onPermission: () => void;
  permissionMessage: string;
  permissionLabel: string;
  busy: boolean;
  landscape?: boolean;
};

export function Viewfinder({
  preset, adjustments, ratio, frameOrientation, dateStamp, facing, flash,
  live, checkingPermission, paused, cameraRef, shutterOpacity,
  onReady, onError, onPermission, permissionMessage, permissionLabel, busy, landscape = false,
}: Props) {
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [frameWidth] = useState(() => new Animated.Value(0));
  const [frameHeight] = useState(() => new Animated.Value(0));
  const measured = useRef(false);
  useEffect(() => {
    if (!bounds.width || !bounds.height) return;
    const maxHeight = Math.max(1, bounds.height - (landscape ? 24 : 32));
    const horizontalMargin = landscape ? 28 : 40;
    const aspect = ratioValue(ratio, frameOrientation);
    const targetWidth = Math.min(Math.max(1, bounds.width - horizontalMargin), maxHeight * aspect);
    const duration = measured.current ? 280 : 0;
    measured.current = true;
    const animation = Animated.parallel([
      Animated.timing(frameWidth, { toValue: targetWidth, duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
      Animated.timing(frameHeight, { toValue: targetWidth / aspect, duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
    ]);
    animation.start();
    return () => animation.stop();
  }, [ratio, frameOrientation, bounds, frameWidth, frameHeight, landscape]);

  return <View style={styles.container} onLayout={({ nativeEvent: { layout } }) => setBounds({ width: layout.width, height: layout.height })}>
    <View style={[styles.frameStage, landscape && styles.landscapeFrameStage]}>
      <Animated.View testID="viewfinder-frame" accessibilityLabel={`Viewfinder ${effectiveRatioLabel(ratio, frameOrientation)}`} style={[styles.frame, { width: frameWidth, height: frameHeight }]}>
        <View testID="source-look" style={[StyleSheet.absoluteFill, sourceLook(preset, adjustments)]}>
          {live && !paused && <CameraView key={facing} ref={cameraRef} style={StyleSheet.absoluteFill} facing={facing} flash={flash} mode="picture" mirror={facing === 'front'} mute onCameraReady={onReady} onMountError={(event) => onError(event.message)} />}
        </View>
        {live && <FilmLook preset={preset} adjustments={adjustments} dateStamp={dateStamp} framing />}
        {!live && <View style={styles.placeholder}>
          {checkingPermission
            ? <ActivityIndicator color={colors.muted} size="small" />
            : <>
              <Ionicons name="camera-outline" size={26} color={colors.muted} />
              <Text style={styles.placeholderText}>{permissionMessage}</Text>
              <Pressable accessibilityRole="button" accessibilityLabel={permissionLabel} disabled={busy} onPress={onPermission} style={({ pressed }) => [styles.permissionButton, pressed && { opacity: 0.7 }]}>
                <Text style={styles.permissionText}>{permissionLabel}</Text>
              </Pressable>
            </>}
        </View>}
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: '#fffef7', opacity: shutterOpacity }]} />
      </Animated.View>
    </View>
  </View>;
}

const styles = StyleSheet.create({
  container: { flex: 1, minHeight: 0 },
  frameStage: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingVertical: 8 },
  landscapeFrameStage: { paddingVertical: 0 },
  frame: { borderRadius: 6, overflow: 'hidden', backgroundColor: '#111311' },
  placeholder: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 20, gap: 12 },
  placeholderText: { color: colors.muted, fontSize: 12, textAlign: 'center' },
  permissionButton: { minHeight: 36, paddingHorizontal: 18, borderRadius: 18, backgroundColor: colors.raised, alignItems: 'center', justifyContent: 'center' },
  permissionText: { color: colors.cream, fontSize: 12, fontWeight: '500' },
});
