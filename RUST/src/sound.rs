//! Authentic 1984 BBC Micro SN76489 Sound Chip Synthesizer.
//! Generates procedural square-wave and 15-bit LFSR noise sound effects in memory
//! as 16-bit 22050 Hz mono WAV buffers and plays them via macOS AVAudioPlayer.

use std::collections::HashMap;
use std::f64::consts::PI;

#[cfg(target_os = "macos")]
extern "C" {
    fn elite_audio_register(sound_id: i32, wav_data: *const u8, wav_len: i32);
    fn elite_audio_play(sound_id: i32);
}

pub struct BBCSoundSystem {
    pub enabled: bool,
    sound_ids: HashMap<&'static str, i32>,
}

impl BBCSoundSystem {
    const SAMPLE_RATE: u32 = 22050;

    pub fn new(enabled: bool) -> Self {
        let mut sys = Self {
            enabled,
            sound_ids: HashMap::new(),
        };
        if enabled {
            sys.build_all_sounds();
        }
        sys
    }

    fn register(&mut self, name: &'static str, id: i32, wav_bytes: Vec<u8>) {
        self.sound_ids.insert(name, id);
        #[cfg(target_os = "macos")]
        unsafe {
            elite_audio_register(id, wav_bytes.as_ptr(), wav_bytes.len() as i32);
        }
    }

    fn build_all_sounds(&mut self) {
        self.register("beep", 0, Self::synth_sweep(1150.0, 1150.0, 0.055, 0.30, 0.0, 0.0));
        self.register("boop", 1, Self::synth_sweep(340.0, 250.0, 0.14, 0.35, 0.0, 0.0));
        self.register("laser_pulse", 2, Self::synth_sweep(1550.0, 290.0, 0.12, 0.38, 0.15, 0.0));
        self.register("laser_beam", 3, Self::synth_sweep(1900.0, 520.0, 0.14, 0.38, 0.25, 45.0));
        self.register("laser_military", 4, Self::synth_sweep(2300.0, 180.0, 0.16, 0.42, 0.30, 60.0));
        self.register("laser_mining", 5, Self::synth_sweep(680.0, 140.0, 0.24, 0.42, 0.35, 22.0));
        self.register("explosion", 6, Self::synth_noise(0.65, 0.50, 900.0, 95.0));
        self.register("shield_hit", 7, Self::synth_noise(0.18, 0.42, 1300.0, 260.0));
        self.register("hit_enemy", 8, Self::synth_sweep(620.0, 190.0, 0.09, 0.35, 0.45, 0.0));
        self.register("missile", 9, Self::synth_noise(0.45, 0.38, 1800.0, 420.0));
        self.register("ecm", 10, Self::synth_sweep(900.0, 2200.0, 0.40, 0.32, 0.1, 28.0));
        self.register("warning", 11, Self::synth_sweep(980.0, 740.0, 0.16, 0.35, 0.0, 18.0));
        self.register("scoop", 12, Self::synth_sweep(440.0, 1320.0, 0.22, 0.35, 0.0, 0.0));
        self.register("hyperspace", 13, Self::synth_sweep(180.0, 1650.0, 1.1, 0.36, 0.25, 16.0));
        self.register("dock", 14, Self::synth_sweep(523.25, 1046.5, 0.28, 0.32, 0.0, 12.0));
    }

    pub fn play(&self, name: &str) {
        if !self.enabled {
            return;
        }
        if let Some(&id) = self.sound_ids.get(name) {
            #[cfg(target_os = "macos")]
            unsafe {
                elite_audio_play(id);
            }
        }
    }

    fn pcm_to_wav(samples: &[i16]) -> Vec<u8> {
        let data_size = (samples.len() * 2) as u32;
        let file_size = 36 + data_size;
        let mut buf = Vec::with_capacity(44 + samples.len() * 2);
        buf.extend_from_slice(b"RIFF");
        buf.extend_from_slice(&file_size.to_le_bytes());
        buf.extend_from_slice(b"WAVE");
        buf.extend_from_slice(b"fmt ");
        buf.extend_from_slice(&16u32.to_le_bytes());
        buf.extend_from_slice(&1u16.to_le_bytes()); // PCM
        buf.extend_from_slice(&1u16.to_le_bytes()); // 1 channel (mono)
        buf.extend_from_slice(&Self::SAMPLE_RATE.to_le_bytes());
        buf.extend_from_slice(&(Self::SAMPLE_RATE * 2).to_le_bytes());
        buf.extend_from_slice(&2u16.to_le_bytes()); // block align
        buf.extend_from_slice(&16u16.to_le_bytes()); // 16-bit
        buf.extend_from_slice(b"data");
        buf.extend_from_slice(&data_size.to_le_bytes());
        for &s in samples {
            buf.extend_from_slice(&s.to_le_bytes());
        }
        buf
    }

    fn synth_sweep(
        f_start: f64,
        f_end: f64,
        duration: f64,
        volume: f64,
        noise_mix: f64,
        mod_hz: f64,
    ) -> Vec<u8> {
        let n_samples = (Self::SAMPLE_RATE as f64 * duration) as usize;
        let mut samples = Vec::with_capacity(n_samples);
        let mut phase = 0.0_f64;
        let mut lfsr: u16 = 0x4000;

        for i in 0..n_samples {
            let t = i as f64 / n_samples.max(1) as f64;
            let mut freq = f_start + (f_end - f_start) * t;
            if mod_hz > 0.0 {
                freq *= 1.0 + 0.18 * (2.0 * PI * mod_hz * (i as f64 / Self::SAMPLE_RATE as f64)).sin();
            }
            phase += freq / Self::SAMPLE_RATE as f64;
            let sq = if (phase % 1.0) < 0.5 { 1.0 } else { -1.0 };

            let mut val = sq;
            if noise_mix > 0.0 {
                if i % 12 == 0 {
                    let bit = (lfsr ^ (lfsr >> 1)) & 1;
                    lfsr = (lfsr >> 1) | (bit << 14);
                }
                let n_val = if (lfsr & 1) != 0 { 1.0 } else { -1.0 };
                val = (1.0 - noise_mix) * sq + noise_mix * n_val;
            }

            let env = 1.0 - 0.65 * t;
            let s = (val * volume * env * 32767.0).clamp(-32767.0, 32767.0) as i16;
            samples.push(s);
        }
        Self::pcm_to_wav(&samples)
    }

    fn synth_noise(
        duration: f64,
        volume: f64,
        start_rate: f64,
        end_rate: f64,
    ) -> Vec<u8> {
        let n_samples = (Self::SAMPLE_RATE as f64 * duration) as usize;
        let mut samples = Vec::with_capacity(n_samples);
        let mut lfsr: u16 = 0x7FFF;
        let mut accum = 0.0_f64;

        for i in 0..n_samples {
            let t = i as f64 / n_samples.max(1) as f64;
            let rate = start_rate + (end_rate - start_rate) * t;
            accum += rate / Self::SAMPLE_RATE as f64;
            if accum >= 1.0 {
                accum -= 1.0;
                let bit = (lfsr ^ (lfsr >> 1)) & 1;
                lfsr = (lfsr >> 1) | (bit << 14);
            }
            let n_val = if (lfsr & 1) != 0 { 1.0 } else { -1.0 };
            let env = (1.0 - t).powf(1.3);
            let s = (n_val * volume * env * 32767.0).clamp(-32767.0, 32767.0) as i16;
            samples.push(s);
        }
        Self::pcm_to_wav(&samples)
    }
}
