import { FilmPreset } from './presets';

// Shader units in state; Grain's 0–100% control maps to the core's 0–0.15 range.
export type FilmAdjustments = Pick<FilmPreset, 'exposureOffset' | 'lutIntensity' | 'grainIntensity' | 'vignetteStrength'> & { temperature: number };

export const adjustmentControls = [
  { key: 'temperature', label: '温度', min: -1, max: 1, step: 0.01 },
  { key: 'exposureOffset', label: '曝光', min: -1, max: 1, step: 0.01 },
  { key: 'lutIntensity', label: '强度', min: 0, max: 1, step: 0.01 },
  { key: 'grainIntensity', label: '颗粒', min: 0, max: 0.15, step: 0.0015 },
  { key: 'vignetteStrength', label: '暗角', min: 0, max: 1, step: 0.01 },
] as const;

export function defaultAdjustments(preset: FilmPreset): FilmAdjustments {
  return {
    exposureOffset: preset.exposureOffset, lutIntensity: preset.lutIntensity,
    grainIntensity: preset.grainIntensity, vignetteStrength: preset.vignetteStrength, temperature: 0,
  };
}

export function formatAdjustment(key: keyof FilmAdjustments, value: number) {
  if (key === 'exposureOffset' || key === 'temperature') return `${value >= 0 ? '+' : ''}${value.toFixed(2)}`;
  return `${Math.round(value / (key === 'grainIntensity' ? 0.15 : 1) * 100)}%`;
}
