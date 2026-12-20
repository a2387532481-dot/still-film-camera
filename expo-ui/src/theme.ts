import { Platform } from 'react-native';

export const colors = {
  background: '#191c19',
  panel: '#232621',
  raised: '#30342e',
  line: '#3d4239',
  cream: '#eee9db',
  muted: '#959b89',
  amber: '#e8b963',
  orange: '#ffae63',
};

export const mono = Platform.select({ ios: 'Menlo', android: 'monospace', default: 'monospace' });
export const serif = Platform.select({ ios: 'Georgia', android: 'serif', default: 'Georgia' });
