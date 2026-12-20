import data from './data/presets.json';

export type AspectRatio = '16:9' | '4:3' | '1:1';
export type FrameOrientation = 'portrait' | 'landscape';
export type FilmPreset = {
  id: string;
  name: string;
  subtitle: string;
  lutFileName: string;
  lutIntensity: number;
  grainIntensity: number;
  halationIntensity: number;
  lightLeakIntensity: number;
  chromaticAberration: number;
  vignetteStrength: number;
  exposureOffset: number;
  aspectRatio: AspectRatio | '3:2';
  supportsDateStamp: boolean;
};

export const presets = data as FilmPreset[];
export const ratios: AspectRatio[] = ['16:9', '4:3', '1:1'];
export const effectiveRatioLabel = (ratio: AspectRatio, orientation: FrameOrientation) => {
  const parts = ratio.split(':');
  return orientation === 'portrait' ? parts.reverse().join(':') : ratio;
};
export const ratioValue = (ratio: AspectRatio, orientation: FrameOrientation) => {
  const [width, height] = ratio.split(':').map(Number);
  return orientation === 'portrait' ? height / width : width / height;
};

export const filmStyles: Record<string, { tint: string; tintOpacity: number; accent: string; cardColor: string }> = {
  cpm35: { tint: '#d6a04f', tintOpacity: 0.13, accent: '#cdbb8b', cardColor: '#35362c' },
  'fuji-nc': { tint: '#c89674', tintOpacity: 0.09, accent: '#b5bdc6', cardColor: '#2c3239' },
  'd-classic': { tint: '#bd8c88', tintOpacity: 0.15, accent: '#c3b5a1', cardColor: '#39312f' },
  'ccd-r': { tint: '#80aec1', tintOpacity: 0.1, accent: '#a9b3b8', cardColor: '#2a353b' },
  '135-half': { tint: '#c56d36', tintOpacity: 0.18, accent: '#b4b998', cardColor: '#38372b' },
};

export const samplePhoto = require('../assets/sample-landscape.jpg');

export function formatDateStamp(date: Date) {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `'${pad(date.getFullYear() % 100)} ${pad(date.getMonth() + 1)} ${pad(date.getDate())}`;
}

export type CapturedFrame = {
  adjustments: import('./adjustments').FilmAdjustments;
  uri?: string;
  preset: FilmPreset;
  ratio: AspectRatio;
  frameOrientation: FrameOrientation;
  photoSize?: { width: number; height: number };
  dateStamp: boolean;
  capturedAt: Date;
  isMock: boolean;
  number: number;
};
