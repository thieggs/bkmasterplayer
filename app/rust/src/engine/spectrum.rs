//! Espectro do som que sai, para a tela do knob ("Sem letra: barras"): 16 faixas
//! de 50 Hz a 16 kHz, cada uma de 0 a 15. O callback de saída alimenta (sem
//! alocar) e a API lê o último resultado.

use std::sync::atomic::{AtomicU8, Ordering};
use std::sync::Arc;

use rustfft::{num_complex::Complex, Fft, FftPlanner};

pub const BANDS: usize = 16;
const N: usize = 2048;
/// Faixas mais altas sobem: a música tem menos energia nos agudos (+3 dB por
/// oitava; cada faixa tem ~0,52 oitava).
const TILT_DB_PER_BAND: f32 = 1.5;
/// Janela de dB que vira 0 a 15 (abaixo de -60 dBFS = 0).
const FLOOR_DB: f32 = -60.0;
const RANGE_DB: f32 = 54.0;
/// Quanto cai por conta (20 por segundo): sobe na hora, desce em ~0,5 s.
const RELEASE: f32 = 1.5;

static LEVELS: [AtomicU8; BANDS] = [const { AtomicU8::new(0) }; BANDS];

pub struct Spectrum {
    fft: Arc<dyn Fft<f32>>,
    ring: Vec<f32>,
    pos: usize,
    since: usize,
    hop: usize,
    window: Vec<f32>,
    buf: Vec<Complex<f32>>,
    scratch: Vec<Complex<f32>>,
    edges: [usize; BANDS + 1],
    level: [f32; BANDS],
}

impl Spectrum {
    pub fn new(rate: u32) -> Self {
        let fft = FftPlanner::<f32>::new().plan_fft_forward(N);
        let scratch = vec![Complex::default(); fft.get_inplace_scratch_len()];
        let window = (0..N).map(|i| 0.5 - 0.5 * (2.0 * std::f32::consts::PI * i as f32 / N as f32).cos()).collect();
        let mut edges = [0usize; BANDS + 1];
        for (b, e) in edges.iter_mut().enumerate() {
            let f = 50.0 * (16000.0f32 / 50.0).powf(b as f32 / BANDS as f32);
            *e = ((f * N as f32 / rate.max(1) as f32) as usize).clamp(1, N / 2);
        }
        for b in 1..=BANDS {
            edges[b] = edges[b].max(edges[b - 1] + 1); // toda faixa com pelo menos um bin
        }
        Self {
            fft,
            ring: vec![0.0; N],
            pos: 0,
            since: 0,
            hop: (rate / 20).max(1) as usize,
            window,
            buf: vec![Complex::default(); N],
            scratch,
            edges,
            level: [0.0; BANDS],
        }
    }

    /// Amostras estéreo intercaladas, como o mixer entrega.
    pub fn feed(&mut self, stereo: &[f32]) {
        for f in stereo.chunks_exact(2) {
            self.ring[self.pos] = (f[0] + f[1]) * 0.5;
            self.pos = (self.pos + 1) % N;
            self.since += 1;
            if self.since >= self.hop {
                self.since = 0;
                self.compute();
            }
        }
    }

    fn compute(&mut self) {
        for i in 0..N {
            self.buf[i] = Complex::new(self.ring[(self.pos + i) % N] * self.window[i], 0.0);
        }
        self.fft.process_with_scratch(&mut self.buf, &mut self.scratch);
        // Um seno em escala cheia dá |X| = N/4 no bin dele (janela de Hann).
        let full = 20.0 * (N as f32 / 4.0).log10();
        for (b, (lv, out)) in self.level.iter_mut().zip(&LEVELS).enumerate() {
            let top = self.buf[self.edges[b]..self.edges[b + 1].min(N / 2 + 1)]
                .iter()
                .fold(0.0f32, |m, c| m.max(c.norm_sqr()));
            let db = 10.0 * top.max(1e-12).log10() - full + TILT_DB_PER_BAND * b as f32;
            let v = ((db - FLOOR_DB) * 15.0 / RANGE_DB).clamp(0.0, 15.0);
            *lv = v.max(*lv - RELEASE);
            out.store(lv.round() as u8, Ordering::Relaxed);
        }
    }
}

/// As 16 faixas agora, um dígito hexadecimal cada ("0" a "f").
pub fn levels_hex() -> String {
    LEVELS.iter().map(|l| char::from_digit(l.load(Ordering::Relaxed).min(15) as u32, 16).unwrap_or('0')).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn feed_sine(s: &mut Spectrum, hz: f32, amp: f32, secs: f32) {
        let rate = 48000.0;
        let n = (rate * secs) as usize;
        let mut v = Vec::with_capacity(n * 2);
        for i in 0..n {
            let x = amp * (2.0 * std::f32::consts::PI * hz * i as f32 / rate).sin();
            v.extend([x, x]);
        }
        s.feed(&v);
    }

    #[test]
    fn sine_lights_its_band_and_silence_falls_to_zero() {
        let mut s = Spectrum::new(48000);
        feed_sine(&mut s, 1000.0, 0.5, 0.3);
        // 1 kHz fica na faixa b com 50*320^(b/16) <= 1000: b = 8.
        let l = s.level;
        let max = (0..BANDS).max_by(|&a, &b| l[a].total_cmp(&l[b])).unwrap();
        assert_eq!(max, 8, "{l:?}");
        assert!(l[8] >= 12.0, "{l:?}");
        assert!(l[2] < 2.0 && l[14] < 2.0, "{l:?}");
        feed_sine(&mut s, 1000.0, 0.0, 1.0);
        assert!(s.level.iter().all(|&v| v == 0.0), "{:?}", s.level);
        assert_eq!(levels_hex().len(), BANDS);
    }
}
