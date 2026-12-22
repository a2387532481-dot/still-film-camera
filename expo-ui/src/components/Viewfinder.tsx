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
  onAdjustment?: (key: 'temperature' | 'exposureOffset', value: number) => void;
  onAdvancedToggle?: () => void;
};

export function Viewfinder({
  preset, adjustments, ratio, frameOrientation, dateStamp, facing, flash,
  live, checkingPermission, paused, cameraRef, shutterOpacity,
  onReady, onError, onPermission, permissionMessage, permissionLabel, busy, landscape = false,
  framing, onFramingChange, onResetFraming, onAdjustment, onAdvancedToggle,
}: Props) {
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [frameWidth] = useState(() => new Animated.Value(0));
  const [frameHeight] = useState(() => new Animated.Value(0));
  const measured = useRef(false);
  const [badgeVisible, setBadgeVisible] = useState(false);
  const [gridVisible, setGridVisible] = useState(false);
  const [quickControl, setQuickControl] = useState<'temperature' | 'exposureOffset' | null>(null);
  const [badgeOpacity] = useState(() => new Animated.Value(0));
  const fadeTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frameSize = useRef({ width: 1, height: 1 });
  const framingRef = useRef(framing);
  framingRef.current = framing;
  const gesture = useRef({ startZoom: 1, startDistance: 0, lastDx: 0, lastDy: 0, startTime: 0, lastTap: 0 }).current;
  const lastSurfaceTap = useRef(0);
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
    onStartShouldSetPanResponder: () => false,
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
    const targetRatio = ratioValue(ratio, frameOrientation);
    const maxWidth = Math.max(1, bounds.width - 16);
    const maxHeight = Math.max(1, bounds.height - (landscape ? 16 : 24));
    const targetWidth = Math.min(maxWidth, maxHeight * targetRatio);
    const targetHeight = targetWidth / targetRatio;
    const duration = measured.current ? 280 : 0;
    measured.current = true;
    const animation = Animated.parallel([
      Animated.timing(frameWidth, { toValue: targetWidth, duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
      Animated.timing(frameHeight, { toValue: targetHeight, duration, easing: Easing.inOut(Easing.cubic), useNativeDriver: false }),
    ]);
    animation.start();
    return () => animation.stop();
  }, [ratio, frameOrientation, bounds, frameWidth, frameHeight, landscape]);

  return <View style={styles.container} onLayout={({ nativeEvent: { layout } }) => setBounds({ width: layout.width, height: layout.height })}>
    <View style={[styles.frameStage, landscape && styles.landscapeFrameStage]}>
      <Animated.View testID="viewfinder-frame" accessibilityLabel={`Viewfinder ${effectiveRatioLabel(ratio, frameOrientation)}`} style={[styles.frame, { width: frameWidth, height: frameHeight }]} onTouchEnd={(event) => {
        if (event.target !== event.currentTarget) return;
        const now = Date.now();
        if (now - lastSurfaceTap.current < 320) resetFraming();
        lastSurfaceTap.current = now;
      }} onLayout={({ nativeEvent: { layout } }) => { frameSize.current = { width: layout.width, height: layout.height }; }} {...panResponder.panHandlers}>
        <Animated.View testID="source-look" style={[StyleSheet.absoluteFill, sourceLook(preset, adjustments), { transform: [
          { translateX: 0 },
          { translateY: 0 },
          { scale: 1 },
        ] }]}>
          {live && !paused && <CameraView key={facing} ref={cameraRef} style={StyleSheet.absoluteFill} facing={facing} flash={flash} mode="picture" mirror={facing === 'front'} mute onCameraReady={onReady} onMountError={(event) => onError(event.message)} />}
        </Animated.View>
        {live && <FilmLook preset={preset} adjustments={adjustments} dateStamp={dateStamp} framing />}
        {(framing.zoom > 1.01 || gridVisible) && <Brightline zoom={framing.zoom} panX={framing.panX} panY={framing.panY} grid={gridVisible} size={frameSize.current} />}
        <Pressable accessibilityRole="button" accessibilityLabel="更多设置" onPress={() => { onAdvancedToggle?.(); }} style={styles.moreButton}>
          <Ionicons name="ellipsis-horizontal" size={20} color="#ffffffbb" />
        </Pressable>
        <View style={styles.viewfinderTools}>
          <Pressable accessibilityRole="button" accessibilityLabel="网格" onPress={() => setGridVisible((value) => !value)} style={styles.smallPill}><Ionicons name="grid-outline" size={16} color={gridVisible ? '#e7bd6d' : '#fff'} /></Pressable>
          <View style={styles.centerPills}>
            <Pressable onPress={() => setQuickControl((value) => value === 'temperature' ? null : 'temperature')} style={styles.smallPill}><Ionicons name="thermometer-outline" size={15} color={Math.abs(adjustments.temperature) > 0.05 ? '#e7bd6d' : '#fff'} /></Pressable>
            <Pressable onPress={() => { const lenses = [26, 35, 50, 75]; const current = Math.round(26 * framing.zoom); const next = lenses.find((value) => value > current) ?? lenses[0]; onFramingChange(clampFraming({ zoom: next / 26, panX: 0, panY: 0 })); }} style={styles.smallPill}><Text style={styles.pillText}>{Math.round(26 * framing.zoom)}</Text></Pressable>
            <Pressable onPress={() => setQuickControl((value) => value === 'exposureOffset' ? null : 'exposureOffset')} style={styles.smallPill}><Ionicons name="sunny-outline" size={15} color={Math.abs(adjustments.exposureOffset) > 0.05 ? '#e7bd6d' : '#fff'} /><Text style={styles.pillText}>{Math.abs(adjustments.exposureOffset) < 0.05 ? '0' : `${adjustments.exposureOffset > 0 ? '+' : ''}${adjustments.exposureOffset.toFixed(1)}`}</Text></Pressable>
          </View>
          <View style={styles.toolSpacer} />
        </View>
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
      {!!quickControl && <QuickSlider label={quickControl === 'temperature' ? '色温' : '曝光'} value={adjustments[quickControl]} onChange={(value) => onAdjustment?.(quickControl, value)} />}
    </View>
  </View>;
}

function Brightline({ zoom, panX, panY, grid, size }: { zoom: number; panX: number; panY: number; grid: boolean; size: { width: number; height: number } }) {
  const activeZoom = zoom > 1.01;
  const width = activeZoom ? size.width / zoom : size.width;
  const height = activeZoom ? size.height / zoom : size.height;
  const left = activeZoom ? Math.max(0, Math.min(size.width - width, size.width / 2 + panX * size.width - width / 2)) : 0;
  const top = activeZoom ? Math.max(0, Math.min(size.height - height, size.height / 2 + panY * size.height - height / 2)) : 0;
  return <View pointerEvents="none" style={StyleSheet.absoluteFill}>
    {activeZoom && <>
      <View style={[styles.dim, { left: 0, top: 0, width: size.width, height: top }]} />
      <View style={[styles.dim, { left: 0, top: top + height, width: size.width, height: Math.max(0, size.height - top - height) }]} />
      <View style={[styles.dim, { left: 0, top, width: left, height }]} />
      <View style={[styles.dim, { left: left + width, top, width: Math.max(0, size.width - left - width), height }]} />
    </>}
    <View style={[activeZoom ? styles.brightline : styles.fullGridBox, { width, height, left, top }]}>
      {grid && <><View style={[styles.gridV, { left: '33.333%' }]} /><View style={[styles.gridV, { left: '66.666%' }]} /><View style={[styles.gridH, { top: '33.333%' }]} /><View style={[styles.gridH, { top: '66.666%' }]} /></>}
    </View>
    {activeZoom && <View style={[styles.focalLabel, { left: left + width / 2 - 25, top: Math.max(4, top - 27) }]}><Text style={styles.focalText}>{Math.round(26 * zoom)}mm</Text></View>}
  </View>;
}

function QuickSlider({ label, value, onChange }: { label: string; value: number; onChange: (value: number) => void }) {
  const [width, setWidth] = useState(1);
  const responder = useRef(PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onMoveShouldSetPanResponder: () => true,
    onPanResponderGrant: (event) => onChange((event.nativeEvent.locationX / width) * 2 - 1),
    onPanResponderMove: (event) => onChange(Math.max(-1, Math.min(1, (event.nativeEvent.locationX / width) * 2 - 1))),
  })).current;
  return <View style={styles.quickBar}><Text style={styles.quickLabel}>{label}</Text><View onLayout={({ nativeEvent }) => setWidth(nativeEvent.layout.width)} style={styles.quickTrack} {...responder.panHandlers}><View style={[styles.quickFill, { width: `${(value + 1) * 50}%` }]} /></View><Text style={styles.quickValue}>{value >= 0 ? '+' : ''}{value.toFixed(1)}</Text></View>;
}

const styles = StyleSheet.create({
  container: { flex: 1, minHeight: 0 },
  frameStage: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingVertical: 8 },
  landscapeFrameStage: { paddingVertical: 0 },
  frame: { borderRadius: 16, overflow: 'hidden', backgroundColor: '#000', borderWidth: 1, borderColor: '#ffffff47' },
  dim: { position: 'absolute', backgroundColor: 'rgba(0,0,0,0.58)' },
  brightline: { position: 'absolute', borderWidth: 1.2, borderColor: '#fff', borderRadius: 12, overflow: 'hidden' },
  fullGridBox: { position: 'absolute', overflow: 'hidden' },
  gridV: { position: 'absolute', top: 0, bottom: 0, width: StyleSheet.hairlineWidth, backgroundColor: '#ffffff9c' },
  gridH: { position: 'absolute', left: 0, right: 0, height: StyleSheet.hairlineWidth, backgroundColor: '#ffffff9c' },
  focalLabel: { position: 'absolute', top: '8%', alignSelf: 'center', paddingHorizontal: 8, paddingVertical: 3, borderRadius: 8, backgroundColor: '#0008' },
  focalText: { color: '#fff', fontSize: 11, fontWeight: '600', fontVariant: ['tabular-nums'] },
  moreButton: { position: 'absolute', top: 8, right: 8, width: 36, height: 34, borderRadius: 17, backgroundColor: '#0007', alignItems: 'center', justifyContent: 'center' },
  viewfinderTools: { position: 'absolute', left: 8, right: 8, bottom: 8, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  centerPills: { flexDirection: 'row', gap: 5 },
  toolSpacer: { width: 34 },
  smallPill: { minHeight: 29, minWidth: 34, paddingHorizontal: 8, borderRadius: 15, backgroundColor: '#111a', flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 3 },
  pillText: { color: '#fff', fontSize: 10, fontWeight: '600', fontVariant: ['tabular-nums'] },
  quickBar: { height: 40, marginHorizontal: 22, marginTop: 5, paddingHorizontal: 12, borderRadius: 18, backgroundColor: '#141414', flexDirection: 'row', alignItems: 'center', gap: 10 },
  quickLabel: { color: '#fff', fontSize: 10, width: 28 },
  quickTrack: { flex: 1, height: 22, justifyContent: 'center', overflow: 'hidden', borderRadius: 12, backgroundColor: '#303030' },
  quickFill: { height: 4, backgroundColor: '#d9b66c' },
  quickValue: { color: '#fff', width: 30, textAlign: 'right', fontSize: 10, fontVariant: ['tabular-nums'] },
  zoomBadge: { position: 'absolute', left: 10, top: 10, borderRadius: 15, overflow: 'hidden', backgroundColor: '#00000088' },
  zoomPressable: { paddingHorizontal: 11, paddingVertical: 6 },
  zoomText: { color: '#fff', fontSize: 12, fontWeight: '600', fontVariant: ['tabular-nums'] },
  placeholder: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 20, gap: 12 },
  placeholderText: { color: colors.muted, fontSize: 12, textAlign: 'center' },
  permissionButton: { minHeight: 36, paddingHorizontal: 18, borderRadius: 18, backgroundColor: colors.raised, alignItems: 'center', justifyContent: 'center' },
  permissionText: { color: colors.cream, fontSize: 12, fontWeight: '500' },
});
