import React, { useRef, useState } from 'react';
import {
  ActivityIndicator, Animated, AppState, Linking, Platform, Pressable,
  StyleSheet, Text, useWindowDimensions, View,
} from 'react-native';
import { CameraType, CameraView, useCameraPermissions } from 'expo-camera';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { Ionicons } from '@expo/vector-icons';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { CapturedFrame, FilmPreset, AspectRatio, formatDateStamp, presets, ratios } from './src/presets';
import { colors, mono } from './src/theme';
import { TopBar, FlashMode } from './src/components/TopBar';
import { Viewfinder } from './src/components/Viewfinder';
import { PresetSelector } from './src/components/PresetSelector';
import { PreviewModal } from './src/components/PreviewModal';
import { FilmPhoto } from './src/components/FilmLook';
import { defaultAdjustments, FilmAdjustments } from './src/adjustments';
import { AdjustmentPanel } from './src/components/AdjustmentPanel';

const selectionHaptic = () => { void Haptics.selectionAsync().catch(() => {}); };
const useNativeAnimations = Platform.OS !== 'web';

function FilmCamera() {
  const [permission, requestPermission, getPermission] = useCameraPermissions();
  const [preset, setPreset] = useState(presets[0]);
  const [adjustmentsByCamera, setAdjustmentsByCamera] = useState<Record<string, FilmAdjustments>>({});
  const [adjustmentsVisible, setAdjustmentsVisible] = useState(false);
  const adjustments = adjustmentsByCamera[preset.id] ?? defaultAdjustments(preset);
  const compact = useWindowDimensions().height < 700;
  const [ratio, setRatio] = useState<AspectRatio>('4:3');
  const [flash, setFlash] = useState<FlashMode>('auto');
  const [wantsDate, setWantsDate] = useState(true);
  const [facing, setFacing] = useState<CameraType>('back');
  const [cameraReady, setCameraReady] = useState(false);
  const [cameraError, setCameraError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [requesting, setRequesting] = useState(false);
  const [previewVisible, setPreviewVisible] = useState(false);
  const [count, setCount] = useState(0);
  const [message, setMessage] = useState<string | null>(null);
  const [active, setActive] = useState(AppState.currentState === 'active');
  const [frame, setFrame] = useState<CapturedFrame>({ preset: presets[0], adjustments: defaultAdjustments(presets[0]), ratio: '4:3', dateStamp: true, capturedAt: new Date(), isMock: true, number: 0 });
  const cameraRef = useRef<CameraView>(null);
  const captureLock = useRef(false);
  const [shutterOpacity] = useState(() => new Animated.Value(0));
  const [shutterScale] = useState(() => new Animated.Value(1));
  const [thumbnailScale] = useState(() => new Animated.Value(1));
  const dateEnabled = wantsDate && preset.supportsDateStamp;
  const live = !!permission?.granted && !cameraError;

  React.useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      setActive(state === 'active');
      if (state !== 'active') setCameraReady(false);
      if (state === 'active') void getPermission();
    });
    return () => subscription.remove();
  }, [getPermission]);

  const choosePreset = (next: FilmPreset) => {
    if (captureLock.current) return;
    selectionHaptic();
    setPreset(next);
    setMessage(null);
  };

  const enableCamera = async () => {
    if (requesting) return;
    setRequesting(true);
    selectionHaptic();
    try {
      if (permission?.granted && cameraError) {
        setCameraError(null);
        setCameraReady(false);
      } else if (permission && !permission.canAskAgain && !permission.granted) {
        if (Platform.OS === 'web') setMessage('Allow camera access in your browser site settings, then reload.');
        else await Linking.openSettings();
      } else {
        const result = await requestPermission();
        if (!result.granted) setMessage('Camera access is off. Sample capture is available.');
      }
    } catch {
      setMessage('Camera unavailable. Sample capture is available.');
    } finally {
      setRequesting(false);
    }
  };

  const takePhoto = async () => {
    if (captureLock.current || previewVisible || !active || (live && !cameraReady)) return;
    captureLock.current = true;
    setBusy(true);
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Heavy).catch(() => {});
    Animated.sequence([
      Animated.timing(shutterOpacity, { toValue: 0.95, duration: 65, useNativeDriver: useNativeAnimations }),
      Animated.timing(shutterOpacity, { toValue: 0, duration: 340, useNativeDriver: useNativeAnimations }),
    ]).start();
    try {
      const capturedAt = new Date();
      let uri: string | undefined;
      if (live) {
        if (!cameraRef.current) throw new Error('Camera is not ready');
        const photo = await cameraRef.current.takePictureAsync({ quality: 0.9, exif: false });
        if (!photo?.uri) throw new Error('No photo returned');
        uri = photo.uri;
      }
      const number = count + 1;
      setFrame({ uri, preset, adjustments: { ...adjustments }, ratio, dateStamp: dateEnabled, capturedAt, isMock: !live, number });
      setCount(number);
      setMessage(null);
      Animated.sequence([
        Animated.spring(thumbnailScale, { toValue: 1.13, speed: 25, bounciness: 5, useNativeDriver: useNativeAnimations }),
        Animated.spring(thumbnailScale, { toValue: 1, speed: 20, bounciness: 4, useNativeDriver: useNativeAnimations }),
      ]).start();
    } catch {
      setMessage('Could not capture. Try again.');
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error).catch(() => {});
    } finally {
      captureLock.current = false;
      setBusy(false);
    }
  };

  const permissionLabel = requesting ? 'Opening…' : cameraError ? 'Retry camera' : permission && !permission.canAskAgain && !permission.granted ? 'Open settings' : 'Enable camera';
  const openPreview = () => {
    selectionHaptic();
    setCameraReady(false);
    setPreviewVisible(true);
  };

  return <SafeAreaView style={styles.safe}>
    <StatusBar style="light" />
    <View style={styles.cameraBody}>
      <TopBar preset={preset} ratio={ratio} flash={flash} dateStamp={dateEnabled} disabled={busy}
        adjustmentsVisible={adjustmentsVisible} onAdjust={() => { selectionHaptic(); setAdjustmentsVisible((value) => !value); }}
        onRatio={() => { selectionHaptic(); setRatio((value) => ratios[(ratios.indexOf(value) + 1) % ratios.length]); }}
        onFlash={() => { selectionHaptic(); setFlash((value) => value === 'auto' ? 'on' : value === 'on' ? 'off' : 'auto'); }}
        onDate={() => { selectionHaptic(); setWantsDate((value) => !value); }}
        onFlip={() => { selectionHaptic(); setCameraReady(false); setFacing((value) => value === 'back' ? 'front' : 'back'); }} />
      <Viewfinder preset={preset} adjustments={adjustments} ratio={ratio} dateStamp={dateEnabled ? formatDateStamp(new Date()) : undefined}
        facing={facing} flash={flash} live={live} paused={previewVisible || !active} cameraRef={cameraRef} shutterOpacity={shutterOpacity}
        onReady={() => setCameraReady(true)}
        onError={(error) => { setCameraError(error); setCameraReady(false); setMessage('Camera unavailable. Sample capture is available.'); }}
        onPermission={() => { void enableCamera(); }} permissionLabel={permissionLabel} busy={busy || requesting} />
      <View style={[styles.dock, compact && styles.compactDock]}>
        {adjustmentsVisible ? <AdjustmentPanel cameraName={preset.name} values={adjustments} disabled={busy}
          onChange={(key, value) => setAdjustmentsByCamera((current) => ({ ...current, [preset.id]: { ...(current[preset.id] ?? defaultAdjustments(preset)), [key]: value } }))}
          onReset={() => { selectionHaptic(); setAdjustmentsByCamera((current) => ({ ...current, [preset.id]: defaultAdjustments(preset) })); }} />
          : <PresetSelector selected={preset} onSelect={choosePreset} disabled={busy} />}
        <View style={[styles.shutterRow, compact && styles.compactShutterRow]}>
          <Animated.View style={{ transform: [{ scale: thumbnailScale }] }}>
            <Pressable accessibilityRole="button" accessibilityLabel={count ? `Open latest photo, frame ${count}` : 'Open sample photo preview'} disabled={busy} onPress={openPreview} style={({ pressed }) => [styles.thumbnailButton, pressed && { opacity: 0.65 }]}>
              <FilmPhoto uri={frame.uri} preset={frame.preset} adjustments={frame.adjustments} />
              {count > 0 && <View style={styles.countBadge}><Text style={styles.countText}>{count}</Text></View>}
            </Pressable>
          </Animated.View>
          <Animated.View style={{ transform: [{ scale: shutterScale }] }}>
            <Pressable accessibilityRole="button" accessibilityLabel={live ? 'Take photo' : 'Take demo photo'} accessibilityState={{ disabled: busy || (live && !cameraReady), busy }} disabled={busy || (live && !cameraReady)} onPress={() => { void takePhoto(); }}
              onPressIn={() => Animated.spring(shutterScale, { toValue: 0.94, useNativeDriver: useNativeAnimations, speed: 35 }).start()}
              onPressOut={() => Animated.spring(shutterScale, { toValue: 1, useNativeDriver: useNativeAnimations, speed: 20 }).start()} style={styles.shutterOuter}>
              <View style={styles.shutterInner}>{busy && <ActivityIndicator color="#6b705e" size="small" />}</View>
            </Pressable>
          </Animated.View>
          <Pressable accessibilityRole="button" accessibilityLabel="Open film reel" disabled={busy} onPress={openPreview} style={({ pressed }) => [styles.reelButton, pressed && { opacity: 0.65 }]}>
            <Ionicons name="film-outline" size={25} color={colors.cream} />
          </Pressable>
        </View>
        {message && <Text numberOfLines={2} accessibilityLiveRegion="polite" style={styles.feedback}>{message}</Text>}
      </View>
    </View>
    <PreviewModal frame={frame} visible={previewVisible} onClose={() => setPreviewVisible(false)} />
  </SafeAreaView>;

}

export default function App() {
  return <SafeAreaProvider><FilmCamera /></SafeAreaProvider>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.background },
  cameraBody: { flex: 1, minHeight: 0, width: '100%', maxWidth: 520, alignSelf: 'center' },
  dock: { backgroundColor: colors.panel, borderTopLeftRadius: 24, borderTopRightRadius: 24, paddingTop: 12, paddingBottom: 14 },
  compactDock: { paddingTop: 4, paddingBottom: 8 },
  compactShutterRow: { height: 80, marginTop: 8 },
  shutterRow: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', paddingHorizontal: 42, height: 88, marginTop: 16 },
  thumbnailButton: { width: 48, height: 48, borderRadius: 12, padding: 3, backgroundColor: '#4a5042', overflow: 'hidden' },
  countBadge: { position: 'absolute', bottom: 2, right: 2, borderRadius: 5, paddingVertical: 2, paddingHorizontal: 4, backgroundColor: '#191c19cc' },
  countText: { color: colors.cream, fontFamily: mono, fontSize: 8 },
  shutterOuter: { width: 80, height: 80, borderRadius: 40, borderWidth: 2, borderColor: '#c3c6b6', padding: 5, backgroundColor: '#171b15', boxShadow: '0px 4px 10px #00000040' },
  shutterInner: { flex: 1, borderRadius: 35, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.cream, borderWidth: 2, borderTopColor: '#fffbea', borderLeftColor: '#f6f3df', borderRightColor: '#c0beaa', borderBottomColor: '#a5a891' },
  reelButton: { width: 48, height: 48, borderRadius: 16, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.raised },
  feedback: { height: 24, fontSize: 10, lineHeight: 12, color: colors.muted, textAlign: 'center', marginTop: 8, paddingHorizontal: 24 },
});
