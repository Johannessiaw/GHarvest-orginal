package com.johannessiaw.gharvest;

import android.util.Base64;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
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
    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private OrtSession session;

    @PluginMethod
    public void synthesize(PluginCall call) {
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

        try {
            executor.execute(() -> {
                try {
                    byte[] audio = synthesizeChunks(chunks);
                    call.resolve(new JSObject().put("audioBase64", Base64.encodeToString(audio, Base64.NO_WRAP)));
                } catch (Exception error) {
                    String detail = error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage();
                    call.reject("Offline Twi TTS failed: " + detail, error);
                }
            });
        } catch (RuntimeException error) {
            call.reject("Offline Twi TTS is not available right now.", error);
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

        return encodeWav(pcm.toByteArray());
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

    private byte[] encodeWav(byte[] pcm) throws Exception {
        ByteArrayOutputStream wav = new ByteArrayOutputStream(44 + pcm.length);
        wav.write(new byte[] { 'R', 'I', 'F', 'F' });
        writeIntLittleEndian(wav, 36 + pcm.length);
        wav.write(new byte[] { 'W', 'A', 'V', 'E', 'f', 'm', 't', ' ' });
        writeIntLittleEndian(wav, 16);
        writeShortLittleEndian(wav, 1);
        writeShortLittleEndian(wav, 1);
        writeIntLittleEndian(wav, SAMPLE_RATE);
        writeIntLittleEndian(wav, SAMPLE_RATE * 2);
        writeShortLittleEndian(wav, 2);
        writeShortLittleEndian(wav, 16);
        wav.write(new byte[] { 'd', 'a', 't', 'a' });
        writeIntLittleEndian(wav, pcm.length);
        wav.write(pcm);
        return wav.toByteArray();
    }

    private void writeIntLittleEndian(ByteArrayOutputStream output, int value) {
        output.write(value & 0xFF);
        output.write((value >>> 8) & 0xFF);
        output.write((value >>> 16) & 0xFF);
        output.write((value >>> 24) & 0xFF);
    }

    private void writeShortLittleEndian(ByteArrayOutputStream output, int value) {
        output.write(value & 0xFF);
        output.write((value >>> 8) & 0xFF);
    }
}
