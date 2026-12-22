import React from 'react';
import { Image, ImageSourcePropType, StyleSheet, View } from 'react-native';

const cameraIcons: Record<string, ImageSourcePropType> = {
  cpm35: require('../../assets/camera-icons/cam_cpm35.png'),
  'fuji-nc': require('../../assets/camera-icons/cam_fuji_nc.png'),
  'd-classic': require('../../assets/camera-icons/cam_d_classic.png'),
  'ccd-r': require('../../assets/camera-icons/cam_ccd_r.png'),
  '135-half': require('../../assets/camera-icons/cam_135_half.png'),
  'gr3-neg': require('../../assets/camera-icons/cam_gr3_neg.png'),
  'lumix-l': require('../../assets/camera-icons/cam_lumix_l.png'),
  'inst-p': require('../../assets/camera-icons/cam_inst_p.png'),
};

export function CameraGlyph({ id }: { id: string }) {
  const source = cameraIcons[id] ?? cameraIcons.cpm35;
  return (
    <View accessible={false} style={styles.wrap}>
      <Image source={source} resizeMode="contain" style={styles.icon} />
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { width: 62, height: 44, alignItems: 'center', justifyContent: 'center' },
  icon: { width: 62, height: 44 },
});
