// tts_engine.cpp — Sprachausgabe mit Pocket TTS (Kyutai) über llama.cpp/libmtmd.
//
// Pocket TTS ist ein kleines CALM-Modell (~100 M Parameter): Der Transformer liefert pro
// Schritt einen Zustand, der Flow-Decoder macht daraus 80 ms Audio (Mimi-Codec, 24 kHz).
// Ablauf je Satz: ae_tts_begin() → ae_tts_next() bis AE_DONE. ae_tts_next() gibt den
// seit dem letzten Aufruf entstandenen Ton zurück, damit die App schon abspielen kann.

#include "agent_engine.h"
#include "llama.h"
#include "mtmd.h"
#include "mtmd-helper.h"

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

struct ae_tts {
    llama_model * model = nullptr;
    llama_context * lctx = nullptr;
    mtmd_context * mctx = nullptr;
    mtmd_helper_gen_audio * gen = nullptr;
    mtmd_bitmap * voice = nullptr;
    std::string voice_name;
    std::atomic<bool> stop{false};
    std::string last_error;
    std::string text;
    // Zustand der laufenden Erzeugung
    bool active = false;
    bool ended = false;
    const float * h_state = nullptr;
    int32_t n_frames = 0;
    int32_t max_frames = 0;
    int32_t sample_rate = 24000;
    std::vector<float> pcm;
};

static void ae_tts_log(enum ggml_log_level, const char *, void *) {}

static int32_t tts_copy(const std::string & s, char * buf, int32_t len) {
    if (buf && len > 0) {
        size_t n = s.size() < (size_t) len - 1 ? s.size() : (size_t) len - 1;
        memcpy(buf, s.data(), n);
        buf[n] = '\0';
    }
    return (int32_t) s.size();
}

static void tts_free_parts(ae_tts * t) {
    if (t->gen) mtmd_helper_gen_audio_free(t->gen);
    if (t->voice) mtmd_bitmap_free(t->voice);
    if (t->mctx) mtmd_free(t->mctx);
    if (t->lctx) llama_free(t->lctx);
    if (t->model) llama_model_free(t->model);
    t->gen = nullptr;
    t->voice = nullptr;
    t->mctx = nullptr;
    t->lctx = nullptr;
    t->model = nullptr;
}

extern "C" {

ae_tts * ae_tts_create(const char * model_path, const char * mmproj_path, const char * voice,
                       int32_t n_threads, int32_t use_gpu, char * err, int32_t err_len) {
    static std::atomic<bool> backend_ready{false};
    if (!backend_ready.exchange(true)) {
        if (!getenv("AE_VERBOSE")) {
            llama_log_set(ae_tts_log, nullptr);
            mtmd_helper_log_set(ae_tts_log, nullptr);
        }
        llama_backend_init();
    }
    if (n_threads <= 0) n_threads = (int32_t) std::max(2u, std::min(4u, std::thread::hardware_concurrency() / 2));
    auto * t = new ae_tts();

    llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = use_gpu ? -1 : 0;
    t->model = llama_model_load_from_file(model_path, mp);
    if (!t->model) {
        tts_copy("Pocket-TTS-Modell konnte nicht geladen werden", err, err_len);
        delete t;
        return nullptr;
    }

    llama_context_params cp = llama_context_default_params();
    cp.n_ctx = 4096; // Obergrenze des KV-Caches (Stimme + Satz + Audio-Schritte)
    cp.n_batch = 512;
    cp.n_ubatch = 512;
    cp.n_seq_max = 1;
    cp.n_threads = n_threads;
    cp.n_threads_batch = n_threads;
    cp.embeddings = true; // der Flow-Decoder braucht die versteckten Zustände
    cp.no_perf = true;
    t->lctx = llama_init_from_model(t->model, cp);
    if (!t->lctx) {
        tts_copy("Pocket TTS: Kontext konnte nicht angelegt werden", err, err_len);
        tts_free_parts(t);
        delete t;
        return nullptr;
    }

    mtmd_context_params mtp = mtmd_context_params_default();
    mtp.use_gpu = use_gpu != 0;
    mtp.n_threads = n_threads;
    mtp.print_timings = false;
    mtp.warmup = false;
    t->mctx = mtmd_init_from_file(mmproj_path, t->model, mtp);
    if (!t->mctx || mtmd_gen_audio_get_info(t->mctx).type == MTMD_GEN_AUDIO_TYPE_NONE) {
        tts_copy("Pocket TTS: Projektor-Datei fehlt oder kann kein Audio erzeugen", err, err_len);
        tts_free_parts(t);
        delete t;
        return nullptr;
    }
    const auto info = mtmd_gen_audio_get_info(t->mctx);
    t->sample_rate = info.sample_rate > 0 ? info.sample_rate : 24000;

    // Stimme: eingebaute Stimme (Name) oder eine Sprachprobe (wav/mp3)
    const std::string v = voice ? voice : "";
    const bool is_file = v.size() > 4 && (v.rfind(".wav") == v.size() - 4 || v.rfind(".mp3") == v.size() - 4);
    if (is_file) {
        auto w = mtmd_helper_bitmap_init_from_file(t->mctx, v.c_str(), false, mtmd_helper_init_opt_default());
        t->voice = w.bitmap;
        t->voice_name = v;
    } else if (info.n_voices > 0) {
        const char * name = v.empty() ? mtmd_gen_audio_voice_name(t->mctx, 0) : v.c_str();
        t->voice = mtmd_gen_audio_get_voice(t->mctx, name);
        if (!t->voice && !v.empty()) {
            name = mtmd_gen_audio_voice_name(t->mctx, 0);
            t->voice = mtmd_gen_audio_get_voice(t->mctx, name);
        }
        if (name) t->voice_name = name;
    }
    if (!t->voice) {
        tts_copy("Pocket TTS: keine Stimme gefunden (Sprachprobe oder eingebaute Stimme nötig)", err, err_len);
        tts_free_parts(t);
        delete t;
        return nullptr;
    }

    t->gen = mtmd_helper_gen_audio_init(t->lctx, t->mctx);
    if (!t->gen) {
        tts_copy("Pocket TTS: Erzeugung lässt sich nicht starten", err, err_len);
        tts_free_parts(t);
        delete t;
        return nullptr;
    }
    tts_copy("", err, err_len);
    return t;
}

void ae_tts_destroy(ae_tts * t) {
    if (!t) return;
    tts_free_parts(t);
    delete t;
}

// Name der Stimme, die geladen ist (eingebaut) bzw. Pfad der Sprachprobe.
const char * ae_tts_voice(ae_tts * t) { return t ? t->voice_name.c_str() : ""; }

int32_t ae_tts_sample_rate(ae_tts * t) { return t ? t->sample_rate : 0; }

// Namen der eingebauten Stimmen, durch \n getrennt. Rückgabe: benötigte Länge.
int32_t ae_tts_voices(ae_tts * t, char * buf, int32_t buf_len) {
    std::string s;
    if (t && t->mctx) {
        for (int32_t i = 0;; i++) {
            const char * n = mtmd_gen_audio_voice_name(t->mctx, i);
            if (!n) break;
            if (!s.empty()) s += '\n';
            s += n;
        }
    }
    return tts_copy(s, buf, buf_len);
}

// Startet einen Satz. temp < 0: Vorgabe des Modells. Rückgabe 0 = ok, sonst Fehler.
int32_t ae_tts_begin(ae_tts * t, const char * text, float temp, int32_t seed) {
    if (!t || !t->gen || !text || !text[0]) return AE_ERROR;
    t->stop.store(false);
    t->active = false;
    t->ended = false;
    t->n_frames = 0;
    t->pcm.clear();
    t->text = text;
    llama_memory_clear(llama_get_memory(t->lctx), true);
    mtmd_helper_gen_audio_reset(t->gen);

    mtmd_helper_gen_audio_inp inp = mtmd_helper_gen_audio_inp_default();
    inp.stream = true;
    inp.seq_id = 0;
    inp.prompt = t->text.c_str();
    inp.prompt_len = t->text.size();
    inp.speaker_ref = t->voice;
    inp.temp = temp;
    inp.seed = seed < 0 ? UINT32_MAX : (uint32_t) seed;
    inp.out_type = MTMD_HELPER_GEN_AUDIO_OUTTYPE_PCM;
    if (mtmd_helper_gen_audio_set_input(t->gen, &inp) != 0) {
        t->last_error = "Pocket TTS: Text wurde abgelehnt";
        return AE_ERROR;
    }
    for (;;) {
        if (t->stop.load()) return AE_DONE;
        const int32_t r = mtmd_helper_gen_audio_step_prompt(t->gen, (int32_t) llama_n_batch(t->lctx));
        if (r < 0) {
            t->last_error = "Pocket TTS: Verarbeitung des Texts fehlgeschlagen";
            return AE_ERROR;
        }
        if (r == 0) break;
    }
    // Obergrenze: ca. 12,5 Schritte je Sekunde, großzügig 0,25 s je Zeichen + 3 s
    const int32_t mf = mtmd_helper_gen_audio_max_frames(t->gen);
    const int32_t by_len = (int32_t) (t->text.size() * 3.2 + 40);
    t->max_frames = mf > 0 ? std::min(mf, by_len) : by_len;
    t->h_state = llama_get_embeddings_ith(t->lctx, -1);
    if (!t->h_state) {
        t->last_error = "Pocket TTS: kein Zustand nach dem Text";
        return AE_ERROR;
    }
    t->active = true;
    return 0;
}

// Rechnet bis zu max_steps Schritte (je ~80 ms Audio) und liefert den neuen Ton.
// *out_pcm (float, mono) gehört der Engine und gilt bis zum nächsten Aufruf.
// Rückgabe: Anzahl Samples (>= 0), AE_DONE wenn der Satz fertig ist (dann ggf. noch
// Rest in *out_pcm, Anzahl in *out_n), AE_ERROR bei Fehler.
int32_t ae_tts_next(ae_tts * t, int32_t max_steps, const float ** out_pcm, int32_t * out_n) {
    if (out_n) *out_n = 0;
    if (out_pcm) *out_pcm = nullptr;
    if (!t || !t->gen) return AE_ERROR;
    if (!t->active) return AE_DONE;
    if (max_steps <= 0) max_steps = 1;
    bool stop = false;
    for (int32_t i = 0; i < max_steps && !stop && !t->ended; i++) {
        if (t->stop.load() || t->n_frames >= t->max_frames) {
            t->ended = true;
            break;
        }
        const float * h_next = nullptr;
        if (mtmd_helper_gen_audio_step_gen(t->gen, LLAMA_TOKEN_NULL, t->h_state, &h_next, &stop) != 0) {
            t->last_error = "Pocket TTS: Schritt fehlgeschlagen";
            t->active = false;
            return AE_ERROR;
        }
        if (!h_next) {
            t->ended = true;
            break;
        }
        t->h_state = h_next;
        t->n_frames++;
    }
    if (stop) t->ended = true;
    if (t->ended) mtmd_helper_gen_audio_flush(t->gen);

    int32_t rate = 0;
    const char * data = nullptr;
    size_t len = 0;
    int64_t n = 0;
    if (mtmd_helper_gen_audio_get_output(t->gen, &rate, &data, &len, &n) != 0) {
        t->last_error = "Pocket TTS: Ton konnte nicht gelesen werden";
        t->active = false;
        return AE_ERROR;
    }
    const size_t samples = len / sizeof(float);
    t->pcm.assign((const float *) data, (const float *) data + samples);
    if (out_pcm) *out_pcm = t->pcm.data();
    if (out_n) *out_n = (int32_t) samples;
    if (t->ended) {
        t->active = false;
        return AE_DONE;
    }
    return (int32_t) samples;
}

void ae_tts_stop(ae_tts * t) {
    if (t) t->stop.store(true);
}

const char * ae_tts_last_error(ae_tts * t) { return t ? t->last_error.c_str() : ""; }

} // extern "C"
