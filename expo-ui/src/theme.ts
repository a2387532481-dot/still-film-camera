import { Platform } from 'react-native';

export const colors = {
  background: '#000000',
  panel: '#111111',
  raised: '#1a1a1a',
  line: '#292929',
  cream: '#eee9db',
  muted: '#959b89',
  amber: '#e8b963',
  orange: '#ffae63',
};

export const mono = Platform.select({ ios: 'Menlo', android: 'monospace', default: 'monospace' });
export const serif = Platform.select({ ios: 'Georgia', android: 'serif', default: 'Georgia' });
