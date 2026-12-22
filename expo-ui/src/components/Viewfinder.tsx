/* eslint-disable react-hooks/refs, react-hooks/purity */
import React, { RefObject, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Animated, Easing, PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { CameraType, CameraView } from 'expo-camera';
import * as Haptics from 'expo-haptics';
import { Ionicons } from '@expo/vector-icons';
import { AspectRatio, FilmPreset, FrameOrientation, FramingState, clampFraming, effectiveRatioLabel, ratioValue } from '../presets';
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
  framing: FramingState;
  onFramingChange: (framing: FramingState) => void;
  onResetFraming: () => void;
};

export function Viewfinder({
  preset, adjustments, ratio, frameOrientation, dateStamp, facing, flash,
  live, checkingPermission, paused, cameraRef, shutterOpacity,
  onReady, onError, onPermission, permissionMessage, permissionLabel, busy, landscape = false,
  framing, onFramingChange, onResetFraming,
}: Props) {
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [frameWidth] = useState(() => new Animated.Value(0));
  const [frameHeight] = useState(() => new Animated.Value(0));
  const measured = useRef(false);
  const [badgeVisible, setBadgeVisible] = useState(false);
  const [badgeOpacity] = useState(() => new Animated.Value(0));
  const fadeTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frameSize = useRef({ width: 1, height: 1 });
  const framingRef = useRef(framing);
  framingRef.current = framing;
  const gesture = useRef({ startZoom: 1, startDistance: 0, lastDx: 0, lastDy: 0, startTime: 0, lastTap: 0 }).current;
  const showBadge = () => {
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    setBadgeVisible(true);
    Animated.timing(badgeOpacity, { toValue: 1, duration: 120, useNativeDriver: true }).start();
  };
  const fadeBadge = () => {
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    fadeTimer.current = setTimeout(() => {
      Animated.timing(badgeOpacity, { toValue: 0, duration: 220, useNativeDriver: true }).start(({ finished }) => {
        if (finished) setBadgeVisible(false);
      });
    }, 1500);
  };
  const resetFraming = () => {
    onResetFraming();
    void Haptics.selectionAsync().catch(() => {});
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    Animated.timing(badgeOpacity, { toValue: 0, duration: 160, useNativeDriver: true }).start(() => setBadgeVisible(false));
  };
  const distance = (touches: readonly { pageX: number; pageY: number }[]) => {
    if (touches.length < 2) return 0;
    const dx = touches[0].pageX - touches[1].pageX;
    const dy = touches[0].pageY - touches[1].pageY;
    return Math.max(1, Math.sqrt(dx * dx + dy * dy));
  };
  const liveRef = useRef(live);
  liveRef.current = live;
  const panResponder = useRef(PanResponder.create({
    onStartShouldSetPanResponder: () => liveRef.current,
    onMoveShouldSetPanResponder: (event, state) => liveRef.current && (event.nativeEvent.touches.length >= 2 || Math.abs(state.dx) + Math.abs(state.dy) > 4),
    onPanResponderGrant: (event, state) => {
      gesture.startZoom = framingRef.current.zoom;
      gesture.startDistance = distance(event.nativeEvent.touches);
      gesture.lastDx = state.dx;
      gesture.lastDy = state.dy;
      gesture.startTime = Date.now();
    },
    onPanResponderMove: (event, state) => {
      const touches = event.nativeEvent.touches;
      const current = framingRef.current;
      let hasPinch = false;
      let zoom = current.zoom;
      if (touches.length >= 2) {
        const dist = distance(touches);
        if (gesture.startDistance === 0) {
          gesture.startDistance = dist;
          gesture.startZoom = current.zoom;
        } else {
          hasPinch = true;
          zoom = gesture.startZoom * dist / gesture.startDistance;
        }
      } else {
        gesture.startDistance = 0;
      }
      const canPan = hasPinch || touches.length >= 2 || current.zoom > 1.01;
      const dx = state.dx - gesture.lastDx;
      const dy = state.dy - gesture.lastDy;
      gesture.lastDx = state.dx;
      gesture.lastDy = state.dy;
      if (!canPan) return;
      const next = clampFraming({ zoom, panX: current.panX + dx / Math.max(frameSize.current.width, 1), panY: current.panY + dy / Math.max(frameSize.current.height, 1) });
      onFramingChange(next);
      showBadge();
    },
    onPanResponderRelease: (event, state) => {
      gesture.startDistance = 0;
      const moved = Math.abs(state.dx) + Math.abs(state.dy);
      const now = Date.now();
      if (moved < 12 && now - gesture.startTime < 300) {
        if (now - gesture.lastTap < 320) resetFraming();
        gesture.lastTap = now;
      }
      fadeBadge();
    },
    onPanResponderTerminate: () => {
      gesture.startDistance = 0;
      fadeBadge();
    },
  })).current;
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
      <Animated.View testID="viewfinder-frame" accessibilityLabel={`Viewfinder ${effectiveRatioLabel(ratio, frameOrientation)}`} style={[styles.frame, { width: frameWidth, height: frameHeight }]} onLayout={({ nativeEvent: { layout } }) => { frameSize.current = { width: layout.width, height: layout.height }; }} {...panResponder.panHandlers}>
        <Animated.View testID="source-look" style={[StyleSheet.absoluteFill, sourceLook(preset, adjustments), { transform: [
          { translateX: Animated.multiply(frameWidth, framing.panX) },
          { translateY: Animated.multiply(frameHeight, framing.panY) },
          { scale: framing.zoom },
        ] }]}>
          {live && !paused && <CameraView key={facing} ref={cameraRef} style={StyleSheet.absoluteFill} facing={facing} flash={flash} mode="picture" mirror={facing === 'front'} mute onCameraReady={onReady} onMountError={(event) => onError(event.message)} />}
        </Animated.View>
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
        {badgeVisible && <Animated.View style={[styles.zoomBadge, { opacity: badgeOpacity }]}>
          <Pressable accessibilityRole="button" accessibilityLabel="构图倍率，轻点重置" onPress={resetFraming} style={styles.zoomPressable}>
            <Text style={styles.zoomText}>{framing.zoom.toFixed(1)}×</Text>
          </Pressable>
        </Animated.View>}
      </Animated.View>
    </View>
  </View>;
}

const styles = StyleSheet.create({
  container: { flex: 1, minHeight: 0 },
  frameStage: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingVertical: 8 },
  landscapeFrameStage: { paddingVertical: 0 },
  frame: { borderRadius: 6, overflow: 'hidden', backgroundColor: '#111311' },
  zoomBadge: { position: 'absolute', left: 12, bottom: 12, borderRadius: 15, overflow: 'hidden', backgroundColor: '#00000088' },
  zoomPressable: { paddingHorizontal: 11, paddingVertical: 6 },
  zoomText: { color: '#fff', fontSize: 12, fontWeight: '600', fontVariant: ['tabular-nums'] },
  placeholder: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 20, gap: 12 },
  placeholderText: { color: colors.muted, fontSize: 12, textAlign: 'center' },
  permissionButton: { minHeight: 36, paddingHorizontal: 18, borderRadius: 18, backgroundColor: colors.raised, alignItems: 'center', justifyContent: 'center' },
  permissionText: { color: colors.cream, fontSize: 12, fontWeight: '500' },
});
