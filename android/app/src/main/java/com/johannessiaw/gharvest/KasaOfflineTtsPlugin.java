package com.johannessiaw.gharvest;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import com.getcapacitor.JSArray;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.LongBuffer;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import java.util.zip.GZIPInputStream;

@CapacitorPlugin(name = "KasaOfflineTts")
public class KasaOfflineTtsPlugin extends Plugin {
    private static final long MODEL_SIZE = 112_161_740L;
    private static final int SAMPLE_RATE = 16_000;
    private static final int AUDIO_BUFFER_SIZE = 64 * 1024;
    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private final Object playbackLock = new Object();
    private OrtSession session;
    private AudioTrack activeTrack;
    private long playbackGeneration;

    @PluginMethod
    public void speak(PluginCall call) {
        JSArray inputChunks = call.getArray("inputIds");
        if (inputChunks == null || inputChunks.length() == 0 || inputChunks.length() > 128) {
            call.reject("Offline Twi TTS received no usable speech chunks.");
            return;
        }

        long[][] chunks;
        try {
            chunks = readInputChunks(inputChunks);
        } catch (Exception error) {
            call.reject("Offline Twi TTS received invalid model input.", error);
            return;
        }

        float requestedRate = call.getFloat("rate", 0.95f);
        if (!Float.isFinite(requestedRate)) {
            call.reject("Offline Twi TTS received an invalid speech rate.");
            return;
        }
        final float rate = Math.max(0.7f, Math.min(1.4f, requestedRate));

        final long generation;
        try {
            synchronized (playbackLock) {
                generation = ++playbackGeneration;
                stopActiveTrackLocked();
            }
        } catch (RuntimeException error) {
            call.reject("Could not stop previous offline Twi playback.", error);
            return;
        }

        try {
            executor.execute(() -> {
                try {
                    byte[] pcm = synthesizeChunks(chunks);
                    playPcm(pcm, generation, rate);
                    call.resolve();
                } catch (Exception error) {
                    if (!isCurrentGeneration(generation)) {
                        call.resolve();
                        return;
                    }
                    String detail = error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage();
                    call.reject("Offline Twi TTS failed: " + detail, error);
                }
            });
        } catch (RuntimeException error) {
            call.reject("Offline Twi TTS is not available right now.", error);
        }
    }

    @PluginMethod
    public void stop(PluginCall call) {
        try {
            synchronized (playbackLock) {
                playbackGeneration++;
                stopActiveTrackLocked();
            }
            call.resolve();
        } catch (RuntimeException error) {
            call.reject("Could not stop offline Twi playback.", error);
        }
    }

    private long[][] readInputChunks(JSArray inputChunks) throws Exception {
        long[][] chunks = new long[inputChunks.length()][];
        for (int chunkIndex = 0; chunkIndex < inputChunks.length(); chunkIndex++) {
            JSONArray inputIds = inputChunks.getJSONArray(chunkIndex);
            if (inputIds.length() == 0 || inputIds.length() > 512) {
                throw new IllegalArgumentException("Invalid input chunk length.");
            }
            long[] ids = new long[inputIds.length()];
            for (int tokenIndex = 0; tokenIndex < inputIds.length(); tokenIndex++) {
                long id = inputIds.getLong(tokenIndex);
                if (id < 0 || id > 30) {
                    throw new IllegalArgumentException("Invalid Kasa TTS token.");
                }
                ids[tokenIndex] = id;
            }
            chunks[chunkIndex] = ids;
        }
        return chunks;
    }

    private byte[] synthesizeChunks(long[][] chunks) throws Exception {
        OrtSession activeSession = getSession();
        OrtEnvironment environment = OrtEnvironment.getEnvironment();
        ByteArrayOutputStream pcm = new ByteArrayOutputStream();

        for (int index = 0; index < chunks.length; index++) {
            long[] ids = chunks[index];
            long[] mask = new long[ids.length];
            java.util.Arrays.fill(mask, 1L);
            try (
                OnnxTensor inputIds = OnnxTensor.createTensor(
                    environment,
                    LongBuffer.wrap(ids),
                    new long[] { 1, ids.length }
                );
                OnnxTensor attentionMask = OnnxTensor.createTensor(
                    environment,
                    LongBuffer.wrap(mask),
                    new long[] { 1, mask.length }
                )
            ) {
                Map<String, OnnxTensor> inputs = new HashMap<>();
                inputs.put("input_ids", inputIds);
                inputs.put("attention_mask", attentionMask);
                try (OrtSession.Result result = activeSession.run(inputs)) {
                    float[][] output = (float[][]) result.get(0).getValue();
                    if (output.length == 0 || output[0].length == 0) {
                        throw new IllegalStateException("The Kasa TTS model returned empty audio.");
                    }
                    writePcm16(pcm, output[0]);
                }
            }
            if (index + 1 < chunks.length) {
                pcm.write(new byte[(int) (SAMPLE_RATE * 0.08) * 2]);
            }
        }

        return pcm.toByteArray();
    }

    private void playPcm(byte[] pcm, long generation, float rate) throws Exception {
        if (pcm.length == 0 || pcm.length % 2 != 0) {
            throw new IllegalStateException("The Kasa TTS model returned invalid audio.");
        }
        int minBufferSize = AudioTrack.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        );
        if (minBufferSize <= 0) {
            throw new IllegalStateException("Android could not initialize audio output.");
        }

        AudioTrack track = new AudioTrack.Builder()
            .setAudioAttributes(
                new AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(
                new AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(Math.max(minBufferSize, AUDIO_BUFFER_SIZE))
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build();

        if (track.getState() != AudioTrack.STATE_INITIALIZED) {
            track.release();
            throw new IllegalStateException("Android could not initialize audio output.");
        }
        int playbackRate = Math.round(SAMPLE_RATE * rate);
        if (track.setPlaybackRate(playbackRate) != AudioTrack.SUCCESS) {
            track.release();
            throw new IllegalStateException("Android could not set the requested speech rate.");
        }

        synchronized (playbackLock) {
            if (generation != playbackGeneration) {
                track.release();
                return;
            }
            activeTrack = track;
            try {
                track.play();
            } catch (RuntimeException error) {
                activeTrack = null;
                track.release();
                throw error;
            }
        }

        try {
            int offset = 0;
            while (offset < pcm.length) {
                if (!isActiveTrack(track, generation)) return;
                int count = track.write(pcm, offset, Math.min(32 * 1024, pcm.length - offset), AudioTrack.WRITE_BLOCKING);
                if (count < 0) {
                    throw new IllegalStateException("Android audio output failed with code " + count + ".");
                }
                if (count == 0) {
                    Thread.sleep(10);
                    continue;
                }
                offset += count;
            }

            long totalFrames = pcm.length / 2;
            long timeoutNanos = (totalFrames * 1_000_000_000L / SAMPLE_RATE) + 10_000_000_000L;
            long startedAt = System.nanoTime();
            while (isActiveTrack(track, generation)) {
                if (Integer.toUnsignedLong(track.getPlaybackHeadPosition()) >= totalFrames) return;
                if (System.nanoTime() - startedAt > timeoutNanos) {
                    throw new IllegalStateException("Android audio playback did not finish in time.");
                }
                Thread.sleep(20);
            }
        } finally {
            synchronized (playbackLock) {
                if (activeTrack == track) activeTrack = null;
            }
            track.release();
        }
    }

    private boolean isActiveTrack(AudioTrack track, long generation) {
        synchronized (playbackLock) {
            return generation == playbackGeneration && activeTrack == track;
        }
    }

    private boolean isCurrentGeneration(long generation) {
        synchronized (playbackLock) {
            return generation == playbackGeneration;
        }
    }

    private void stopActiveTrackLocked() {
        if (activeTrack == null) return;
        AudioTrack track = activeTrack;
        activeTrack = null;
        if (track.getPlayState() == AudioTrack.PLAYSTATE_PLAYING) {
            track.pause();
            track.flush();
            track.stop();
        }
    }

    private OrtSession getSession() throws Exception {
        if (session != null) return session;

        File modelFile = new File(getContext().getFilesDir(), "kasa-twi-model.onnx");
        if (!modelFile.isFile() || modelFile.length() != MODEL_SIZE) {
            if (modelFile.exists() && !modelFile.delete()) {
                throw new IllegalStateException("Could not replace the cached Kasa TTS model.");
            }
            File tempFile = new File(getContext().getFilesDir(), "kasa-twi-model.onnx.tmp");
            try (
                 InputStream asset = getContext().getAssets().open("kasa-twi/model_quantized.onnx.gz.bin");
                 InputStream input = new GZIPInputStream(asset);
                 FileOutputStream output = new FileOutputStream(tempFile)) {
                byte[] buffer = new byte[64 * 1024];
                int count;
                while ((count = input.read(buffer)) != -1) {
                    output.write(buffer, 0, count);
                }
            }
            if (tempFile.length() != MODEL_SIZE) {
                tempFile.delete();
                throw new IllegalStateException("The bundled Kasa TTS model is incomplete.");
            }
            if (!tempFile.renameTo(modelFile)) {
                tempFile.delete();
                throw new IllegalStateException("Could not prepare the bundled Kasa TTS model.");
            }
        }

        try (OrtSession.SessionOptions options = new OrtSession.SessionOptions()) {
            options.setIntraOpNumThreads(2);
            options.setInterOpNumThreads(1);
            session = OrtEnvironment.getEnvironment().createSession(modelFile.getAbsolutePath(), options);
        }
        return session;
    }

    private void writePcm16(ByteArrayOutputStream output, float[] samples) {
        for (float sample : samples) {
            float clipped = Math.max(-1.0f, Math.min(1.0f, sample));
            int value = clipped < 0 ? Math.round(clipped * 32768.0f) : Math.round(clipped * 32767.0f);
            output.write(value & 0xFF);
            output.write((value >>> 8) & 0xFF);
        }
    }

}
