import { registerRootComponent } from 'expo';

import App from './App';

if (typeof document !== 'undefined') {
  document.documentElement.style.backgroundColor = '#191c19';
  document.documentElement.style.height = '100%';
  document.body.style.margin = '0';
  document.body.style.height = '100%';
  document.body.style.minHeight = '100vh';
  document.body.style.backgroundColor = '#191c19';
  const rootStyle = document.createElement('style');
  rootStyle.textContent = 'html, body, #root { height: 100%; min-height: 100%; overflow: hidden; }';
  document.head.appendChild(rootStyle);
}

// registerRootComponent calls AppRegistry.registerComponent('main', () => App);
// It also ensures that whether you load the app in Expo Go or in a native build,
// the environment is set up appropriately
registerRootComponent(App);
