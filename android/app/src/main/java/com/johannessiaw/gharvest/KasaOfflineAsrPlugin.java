package com.johannessiaw.gharvest;

import android.Manifest;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.StatFs;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * 100% On-Device Kasa Twi ASR Plugin (Zero API, Zero Google Speech Services).
 *
 * Uses the user's own `JOHANNES02/kasaASR-mobile-tiny` model exported once to
 * sherpa-onnx int8 Whisper format (encoder.int8.onnx, decoder.int8.onnx, tokens.txt).
 *
 * sherpa-onnx is loaded via reflection so both Android Studio and CLI Gradle builds
 * always compile cleanly even before `sherpa-onnx-*.aar` is placed in `android/app/libs/`.
 */
@CapacitorPlugin(
    name = "KasaOfflineAsr",
    permissions = {
        @Permission(strings = { Manifest.permission.RECORD_AUDIO }, alias = "microphone")
    }
)
public class KasaOfflineAsrPlugin extends Plugin {
    private static final String MODEL_DIR_NAME = "kasa-twi-asr";
    private static final String ENCODER_NAME = "encoder.int8.onnx";
    private static final String DECODER_NAME = "decoder.int8.onnx";
    private static final String TOKENS_NAME = "tokens.txt";
    private static final String DEFAULT_BASE_URL =
        "https://huggingface.co/JOHANNES02/kasaASR-mobile-tiny/resolve/main/";
    private static final long ESTIMATED_MODEL_BYTES = 55L * 1024L * 1024L;
    private static final long STORAGE_HEADROOM_BYTES = 40L * 1024L * 1024L;
    private static final int SAMPLE_RATE = 16_000;
    private static final int MAX_RECORD_SECONDS = 15;
    private static final int MAX_SAMPLES = SAMPLE_RATE * MAX_RECORD_SECONDS;
    private static final int CONNECT_TIMEOUT_MS = 20_000;
    private static final int READ_TIMEOUT_MS = 60_000;
    private static final int MAX_REDIRECTS = 6;

    private final ExecutorService asrExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService downloadExecutor = Executors.newSingleThreadExecutor();
    private final Object recognizerLock = new Object();
    private final Object modelInstallLock = new Object();
    private final Object recordLock = new Object();
    private final AtomicBoolean downloadInProgress = new AtomicBoolean(false);
    private final AtomicBoolean cancelDownloadRequested = new AtomicBoolean(false);
    private final AtomicBoolean isRecording = new AtomicBoolean(false);

    private volatile String currentStatus = "not_downloaded";
    private volatile String lastErrorMessage = "";
    private volatile long downloadedBytes = 0L;
    private volatile long totalBytes = ESTIMATED_MODEL_BYTES;
    private volatile int downloadPercent = 0;

    private Object sherpaRecognizer;
    private String activeWhisperLang;
    private AudioRecord audioRecord;
    private Thread recordingThread;
    private float[] capturedSamples;
    private int capturedLength;

    @Override
    public void load() {
        super.load();
        refreshStatus();
        prepareBundledModelInBackground();
    }

    @PluginMethod
    public void getStatus(PluginCall call) {
        if (!downloadInProgress.get()) {
            refreshStatus();
        }
        call.resolve(buildStatusObject());
    }

    @PluginMethod
    public void downloadModel(PluginCall call) {
        if (!isSherpaRuntimeAvailable()) {
            currentStatus = "runtime_missing";
            lastErrorMessage =
                "Place sherpa-onnx Android AAR in android/app/libs/ and rebuild the APK to run Kasa ASR on-device.";
            emitStatus();
            call.reject(lastErrorMessage);
            return;
        }

        if (areModelFilesPresent()) {
            currentStatus = "ready";
            lastErrorMessage = "";
            downloadPercent = 100;
            emitStatus();
            call.resolve(buildStatusObject());
            return;
        }

        if (hasBundledModelAssets()) {
            if (!downloadInProgress.compareAndSet(false, true)) {
                call.resolve(buildStatusObject());
                return;
            }
            downloadExecutor.execute(() -> {
                try {
                    installBundledModelAssets();
                    markModelReady();
                    emitStatus();
                    warmupInBackground();
                    call.resolve(buildStatusObject());
                } catch (Exception error) {
                    currentStatus = "error";
                    lastErrorMessage =
                        error.getMessage() == null
                            ? "Could not install the bundled Kasa ASR model."
                            : error.getMessage();
                    emitStatus();
                    call.reject(lastErrorMessage, error);
                } finally {
                    downloadInProgress.set(false);
                }
            });
            return;
        }

        if (!downloadInProgress.compareAndSet(false, true)) {
            call.resolve(buildStatusObject());
            return;
        }

        cancelDownloadRequested.set(false);
        lastErrorMessage = "";

        String baseUrl = call.getString("baseUrl", DEFAULT_BASE_URL);
        if (baseUrl == null || baseUrl.trim().isEmpty()) {
            baseUrl = DEFAULT_BASE_URL;
        }
        baseUrl = baseUrl.trim();
        if (!baseUrl.endsWith("/")) {
            baseUrl = baseUrl + "/";
        }
        if (!baseUrl.startsWith("https://")) {
            downloadInProgress.set(false);
            call.reject("Kasa ASR model URL must use https://.");
            return;
        }

        final String encoderUrl = call.getString("encoderUrl", baseUrl + ENCODER_NAME);
        final String decoderUrl = call.getString("decoderUrl", baseUrl + DECODER_NAME);
        final String tokensUrl = call.getString("tokensUrl", baseUrl + TOKENS_NAME);
        final String encoderSha = call.getString("encoderSha256", "");
        final String decoderSha = call.getString("decoderSha256", "");
        final String tokensSha = call.getString("tokensSha256", "");

        downloadExecutor.execute(() -> {
            try {
                long freeBytes = getFreeStorageBytes();
                if (freeBytes > 0 && freeBytes < ESTIMATED_MODEL_BYTES + STORAGE_HEADROOM_BYTES) {
                    throw new IOException(
                        "Not enough free storage for Kasa ASR pack. Please free at least 95 MB and try again."
                    );
                }

                File dir = getModelDir();
                if (!dir.exists() && !dir.mkdirs()) {
                    throw new IOException("Could not create Kasa ASR cache folder.");
                }

                currentStatus = "downloading";
                downloadedBytes = 0L;
                totalBytes = ESTIMATED_MODEL_BYTES;
                downloadPercent = 0;
                emitStatus();

                long bytesSoFar = 0L;
                bytesSoFar += downloadFile(
                    encoderUrl,
                    new File(dir, ENCODER_NAME),
                    encoderSha,
                    bytesSoFar,
                    "encoder.int8.onnx"
                );
                bytesSoFar += downloadFile(
                    decoderUrl,
                    new File(dir, DECODER_NAME),
                    decoderSha,
                    bytesSoFar,
                    "decoder.int8.onnx"
                );
                bytesSoFar += downloadFile(
                    tokensUrl,
                    new File(dir, TOKENS_NAME),
                    tokensSha,
                    bytesSoFar,
                    "tokens.txt"
                );

                currentStatus = "ready";
                downloadedBytes = bytesSoFar;
                totalBytes = bytesSoFar;
                downloadPercent = 100;
                lastErrorMessage = "";
                emitStatus();
                warmupInBackground();
                call.resolve(buildStatusObject());
            } catch (InterruptedException cancelled) {
                cleanTempFiles();
                currentStatus = "not_downloaded";
                downloadedBytes = 0L;
                downloadPercent = 0;
                lastErrorMessage = "Download cancelled.";
                emitStatus();
                call.reject("Download cancelled.");
            } catch (Exception error) {
                cleanTempFiles();
                currentStatus = "error";
                String msg = error.getMessage();
                if (msg != null && msg.contains("HTTP 404")) {
                    lastErrorMessage =
                        "Exported ONNX files (encoder.int8.onnx, decoder.int8.onnx, tokens.txt) were not found at that URL yet. Run scripts/export-kasa-asr-onnx.py and upload them to your Hugging Face repo.";
                } else {
                    lastErrorMessage =
                        msg == null || msg.isEmpty()
                            ? "Could not download Kasa Twi ASR pack."
                            : msg;
                }
                emitStatus();
                call.reject(lastErrorMessage, error);
            } finally {
                downloadInProgress.set(false);
                cancelDownloadRequested.set(false);
            }
        });
    }

    @PluginMethod
    public void cancelDownload(PluginCall call) {
        cancelDownloadRequested.set(true);
        call.resolve();
    }

    @PluginMethod
    public void deleteModel(PluginCall call) {
        cancelDownloadRequested.set(true);
        stopRecordingInternal();
        releaseRecognizer();

        File dir = getModelDir();
        if (dir.exists()) {
            File[] children = dir.listFiles();
            if (children != null) {
                for (File child : children) {
                    child.delete();
                }
            }
            dir.delete();
        }

        downloadedBytes = 0L;
        totalBytes = ESTIMATED_MODEL_BYTES;
        downloadPercent = 0;
        lastErrorMessage = "";
        refreshStatus();
        emitStatus();
        call.resolve(buildStatusObject());
    }

    @PluginMethod
    public void startRecording(PluginCall call) {
        if (!isSherpaRuntimeAvailable()) {
            call.reject(
                "On-device Kasa ASR runtime is not packaged in this APK yet. Add sherpa-onnx AAR to android/app/libs/ and rebuild."
            );
            return;
        }
        if (!areModelFilesPresent()) {
            if (!hasBundledModelAssets()) {
                call.reject("Kasa Twi ASR model is not bundled or installed in this APK.");
                return;
            }
            downloadExecutor.execute(() -> {
                try {
                    installBundledModelAssets();
                    markModelReady();
                    emitStatus();
                    getActivity().runOnUiThread(() -> startRecordingWithPermission(call));
                } catch (Exception error) {
                    currentStatus = "error";
                    lastErrorMessage =
                        error.getMessage() == null
                            ? "Could not install the bundled Kasa ASR model."
                            : error.getMessage();
                    emitStatus();
                    call.reject(
                        lastErrorMessage,
                        error
                    );
                }
            });
            return;
        }
        startRecordingWithPermission(call);
    }

    private void startRecordingWithPermission(PluginCall call) {
        if (getPermissionState("microphone") != PermissionState.GRANTED) {
            requestPermissionForAlias("microphone", call, "handleMicPermissionResult");
            return;
        }
        beginAudioCapture(call);
    }

    @PermissionCallback
    private void handleMicPermissionResult(PluginCall call) {
        if (getPermissionState("microphone") == PermissionState.GRANTED) {
            beginAudioCapture(call);
        } else {
            call.reject("Microphone permission was denied. Allow microphone access in Android settings.");
        }
    }

    private void beginAudioCapture(PluginCall call) {
        synchronized (recordLock) {
            if (isRecording.get()) {
                call.resolve();
                return;
            }
            int minBuf = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            );
            if (minBuf <= 0) {
                call.reject("Android could not open the microphone at 16 kHz mono.");
                return;
            }

            try {
                int bufferBytes = Math.max(minBuf * 2, SAMPLE_RATE * 2);
                audioRecord = new AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferBytes
                );
                if (audioRecord.getState() != AudioRecord.STATE_INITIALIZED) {
                    audioRecord.release();
                    audioRecord = null;
                    call.reject("Could not initialize the microphone on this device.");
                    return;
                }
                capturedSamples = new float[MAX_SAMPLES];
                capturedLength = 0;
                isRecording.set(true);
                audioRecord.startRecording();
            } catch (SecurityException se) {
                if (audioRecord != null) {
                    audioRecord.release();
                    audioRecord = null;
                }
                isRecording.set(false);
                call.reject("Microphone permission is required for Kasa ASR.", se);
                return;
            } catch (RuntimeException ex) {
                if (audioRecord != null) {
                    audioRecord.release();
                    audioRecord = null;
                }
                isRecording.set(false);
                call.reject("Could not start microphone recording.", ex);
                return;
            }

            recordingThread = new Thread(() -> {
                short[] chunk = new short[1024];
                while (isRecording.get()) {
                    AudioRecord rec = audioRecord;
                    if (rec == null) break;
                    int read = rec.read(chunk, 0, chunk.length);
                    if (read > 0) {
                        synchronized (recordLock) {
                            if (capturedSamples == null) break;
                            int remaining = MAX_SAMPLES - capturedLength;
                            int toCopy = Math.min(read, remaining);
                            for (int i = 0; i < toCopy; i++) {
                                capturedSamples[capturedLength + i] = chunk[i] / 32768.0f;
                            }
                            capturedLength += toCopy;
                            if (capturedLength >= MAX_SAMPLES) {
                                isRecording.set(false);
                                notifyListeners("recordingLimitReached", new JSObject());
                                break;
                            }
                        }
                    }
                }
            }, "KasaAsrRecordThread");
            recordingThread.start();
            call.resolve();
        }
    }

    @PluginMethod
    public void stopAndTranscribe(PluginCall call) {
        final String language = call.getString("language", "tw");
        float[] samplesSnapshot = stopRecordingAndDrainSamples();
        if (samplesSnapshot == null || samplesSnapshot.length < 1600) {
            JSObject empty = new JSObject();
            empty.put("transcript", "");
            call.resolve(empty);
            return;
        }

        final float[] trimmed = trimAndNormalize(samplesSnapshot);
        if (trimmed.length < 1600) {
            JSObject empty = new JSObject();
            empty.put("transcript", "");
            call.resolve(empty);
            return;
        }

        asrExecutor.execute(() -> {
            try {
                String text = decodeWithSherpa(trimmed, "en-GH".equals(language) ? "en" : "");
                JSObject result = new JSObject();
                result.put("transcript", text);
                call.resolve(result);
            } catch (OutOfMemoryError oom) {
                releaseRecognizer();
                call.reject("Not enough free memory on this phone to run Kasa ASR. Close other apps and try again.");
            } catch (Exception error) {
                call.reject(
                    "Kasa Twi ASR failed: "
                        + (error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage()),
                    error
                );
            }
        });
    }

    @PluginMethod
    public void abortRecording(PluginCall call) {
        stopRecordingInternal();
        call.resolve();
    }

    @PluginMethod
    public void warmup(PluginCall call) {
        if (!isSherpaRuntimeAvailable() || (!areModelFilesPresent() && !hasBundledModelAssets())) {
            JSObject obj = new JSObject();
            obj.put("warmedUp", false);
            call.resolve(obj);
            return;
        }
        final String whisperLang = "en-GH".equals(call.getString("language", "tw")) ? "en" : "";
        asrExecutor.execute(() -> {
            try {
                if (!areModelFilesPresent()) {
                    installBundledModelAssets();
                }
                getOrCreateRecognizer(whisperLang);
                JSObject obj = new JSObject();
                obj.put("warmedUp", true);
                call.resolve(obj);
            } catch (OutOfMemoryError oom) {
                releaseRecognizer();
                JSObject obj = new JSObject();
                obj.put("warmedUp", false);
                call.resolve(obj);
            } catch (Exception ignored) {
                JSObject obj = new JSObject();
                obj.put("warmedUp", false);
                call.resolve(obj);
            }
        });
    }

    public void releaseMemory() {
        stopRecordingInternal();
        releaseRecognizer();
    }

    @Override
    protected void handleOnDestroy() {
        cancelDownloadRequested.set(true);
        stopRecordingInternal();
        releaseRecognizer();
        asrExecutor.shutdownNow();
        downloadExecutor.shutdownNow();
        super.handleOnDestroy();
    }

    private void refreshStatus() {
        if (!isSherpaRuntimeAvailable()) {
            currentStatus = "runtime_missing";
            return;
        }
        if (areModelFilesPresent()) {
            currentStatus = "ready";
            long bytes = getExistingModelBytes();
            downloadedBytes = bytes;
            totalBytes = bytes;
            downloadPercent = 100;
            lastErrorMessage = "";
        } else if ("error".equals(currentStatus)) {
            downloadedBytes = 0L;
        } else if (hasBundledModelAssets()) {
            currentStatus = "bundled";
            downloadedBytes = 0L;
            totalBytes = ESTIMATED_MODEL_BYTES;
            downloadPercent = 0;
            lastErrorMessage = "";
        } else {
            currentStatus = "not_downloaded";
            downloadedBytes = 0L;
            totalBytes = ESTIMATED_MODEL_BYTES;
            downloadPercent = 0;
        }
    }

    private JSObject buildStatusObject() {
        JSObject obj = new JSObject();
        boolean runtimeOk = isSherpaRuntimeAvailable();
        boolean filesOk = areModelFilesPresent();
        boolean bundledAssets = hasBundledModelAssets();
        obj.put("status", currentStatus);
        obj.put("runtimeAvailable", runtimeOk);
        obj.put("downloaded", filesOk);
        obj.put("hasBundledAsset", bundledAssets);
        obj.put("ready", runtimeOk && (filesOk || ("bundled".equals(currentStatus) && bundledAssets)));
        obj.put("downloadedBytes", downloadedBytes);
        obj.put("totalBytes", totalBytes);
        obj.put("percent", downloadPercent);
        obj.put("freeStorageBytes", getFreeStorageBytes());
        obj.put("errorMessage", lastErrorMessage);
        return obj;
    }

    private void emitStatus() {
        notifyListeners("downloadProgress", buildStatusObject());
    }

    private boolean isSherpaRuntimeAvailable() {
        try {
            Class.forName("com.k2fsa.sherpa.onnx.OfflineRecognizer");
            return true;
        } catch (ClassNotFoundException ignored) {
            return false;
        }
    }

    private File getModelDir() {
        return new File(getContext().getFilesDir(), MODEL_DIR_NAME);
    }

    private boolean areModelFilesPresent() {
        File dir = getModelDir();
        File enc = new File(dir, ENCODER_NAME);
        File dec = new File(dir, DECODER_NAME);
        File tok = new File(dir, TOKENS_NAME);
        return enc.isFile() && enc.length() > 1024L && dec.isFile() && dec.length() > 1024L && tok.isFile() && tok.length() > 64L;
    }

    private boolean hasBundledModelAssets() {
        try (
            InputStream encoder = getContext().getAssets().open(MODEL_DIR_NAME + "/" + ENCODER_NAME);
            InputStream decoder = getContext().getAssets().open(MODEL_DIR_NAME + "/" + DECODER_NAME);
            InputStream tokens = getContext().getAssets().open(MODEL_DIR_NAME + "/" + TOKENS_NAME)
        ) {
            return encoder.read() != -1 && decoder.read() != -1 && tokens.read() != -1;
        } catch (IOException ignored) {
            return false;
        }
    }

    private void prepareBundledModelInBackground() {
        if (!isSherpaRuntimeAvailable() || !hasBundledModelAssets() || areModelFilesPresent()) return;
        if (!downloadInProgress.compareAndSet(false, true)) return;
        downloadExecutor.execute(() -> {
            try {
                installBundledModelAssets();
                markModelReady();
                emitStatus();
                warmupInBackground();
            } catch (Exception error) {
                currentStatus = "error";
                lastErrorMessage =
                    error.getMessage() == null
                        ? "Could not install the bundled Kasa ASR model."
                        : error.getMessage();
                emitStatus();
            } finally {
                downloadInProgress.set(false);
            }
        });
    }

    private void markModelReady() {
        currentStatus = "ready";
        downloadedBytes = getExistingModelBytes();
        totalBytes = downloadedBytes;
        downloadPercent = 100;
        lastErrorMessage = "";
    }

    private void installBundledModelAssets() throws IOException {
        synchronized (modelInstallLock) {
            if (areModelFilesPresent()) return;
            if (!hasBundledModelAssets()) {
                throw new IOException("Bundled Kasa ASR assets are missing from the APK.");
            }

            File dir = getModelDir();
            if (!dir.exists() && !dir.mkdirs()) {
                throw new IOException("Could not create Kasa ASR model folder.");
            }

            String[] names = { ENCODER_NAME, DECODER_NAME, TOKENS_NAME };
            long[] minimumBytes = { 1024L * 1024L, 1024L * 1024L, 64L };
            File[] staged = new File[names.length];
            try {
                for (int i = 0; i < names.length; i++) {
                    staged[i] = copyBundledAsset(names[i], minimumBytes[i]);
                }
                for (int i = 0; i < names.length; i++) {
                    File target = new File(dir, names[i]);
                    if (target.exists() && !target.delete()) {
                        throw new IOException("Could not replace bundled Kasa ASR model file.");
                    }
                    if (!staged[i].renameTo(target)) {
                        throw new IOException("Could not save bundled Kasa ASR model file.");
                    }
                    staged[i] = null;
                }
            } finally {
                for (File temp : staged) {
                    if (temp != null && temp.exists()) temp.delete();
                }
            }
        }
    }

    private File copyBundledAsset(String name, long minimumBytes) throws IOException {
        File temp = new File(getModelDir(), name + ".bundle");
        if (temp.exists() && !temp.delete()) {
            throw new IOException("Could not prepare bundled Kasa ASR model file.");
        }
        long copied = 0L;
        try (
            InputStream input = new BufferedInputStream(
                getContext().getAssets().open(MODEL_DIR_NAME + "/" + name),
                64 * 1024
            );
            BufferedOutputStream output = new BufferedOutputStream(new FileOutputStream(temp), 64 * 1024)
        ) {
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = input.read(buffer)) != -1) {
                output.write(buffer, 0, count);
                copied += count;
            }
        } catch (IOException error) {
            temp.delete();
            throw error;
        }
        if (copied < minimumBytes) {
            temp.delete();
            throw new IOException("Bundled Kasa ASR model file is incomplete: " + name);
        }
        return temp;
    }

    private long getExistingModelBytes() {
        File dir = getModelDir();
        return new File(dir, ENCODER_NAME).length()
            + new File(dir, DECODER_NAME).length()
            + new File(dir, TOKENS_NAME).length();
    }

    private void cleanTempFiles() {
        File dir = getModelDir();
        if (!dir.exists()) return;
        File[] files = dir.listFiles();
        if (files == null) return;
        for (File file : files) {
            if (file.getName().endsWith(".download")) {
                file.delete();
            }
        }
    }

    private long getFreeStorageBytes() {
        try {
            StatFs statFs = new StatFs(getContext().getFilesDir().getAbsolutePath());
            return statFs.getAvailableBytes();
        } catch (Exception ignored) {
            return -1L;
        }
    }

    private long downloadFile(
        String urlString,
        File targetFile,
        String expectedSha256,
        long bytesBefore,
        String label
    ) throws Exception {
        File tempFile = new File(targetFile.getParentFile(), targetFile.getName() + ".download");
        if (tempFile.exists()) tempFile.delete();

        HttpURLConnection conn = openWithRedirects(urlString);
        try {
            int code = conn.getResponseCode();
            if (code < 200 || code >= 300) {
                throw new IOException("Could not download " + label + " (HTTP " + code + ").");
            }

            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            long fileBytes = 0L;
            long lastEmitAt = 0L;
            try (
                InputStream in = new BufferedInputStream(conn.getInputStream(), 64 * 1024);
                BufferedOutputStream out = new BufferedOutputStream(new FileOutputStream(tempFile), 64 * 1024)
            ) {
                byte[] buffer = new byte[64 * 1024];
                int n;
                while ((n = in.read(buffer)) != -1) {
                    if (cancelDownloadRequested.get()) {
                        throw new InterruptedException("Cancelled");
                    }
                    digest.update(buffer, 0, n);
                    out.write(buffer, 0, n);
                    fileBytes += n;
                    downloadedBytes = bytesBefore + fileBytes;
                    long now = System.currentTimeMillis();
                    if (now - lastEmitAt >= 250L) {
                        downloadPercent =
                            totalBytes > 0
                                ? (int) Math.min(99L, (downloadedBytes * 100L) / totalBytes)
                                : 0;
                        emitStatus();
                        lastEmitAt = now;
                    }
                }
            }

            if (expectedSha256 != null && !expectedSha256.trim().isEmpty()) {
                currentStatus = "verifying";
                emitStatus();
                String actualHash = toHex(digest.digest());
                if (!actualHash.equalsIgnoreCase(expectedSha256.trim())) {
                    throw new IOException("Checksum mismatch for " + label + ". Please retry.");
                }
                currentStatus = "downloading";
            }

            if (targetFile.exists() && !targetFile.delete()) {
                throw new IOException("Could not replace " + label + ".");
            }
            if (!tempFile.renameTo(targetFile)) {
                throw new IOException("Could not save " + label + ".");
            }
            return fileBytes;
        } finally {
            conn.disconnect();
        }
    }

    private HttpURLConnection openWithRedirects(String startUrl) throws IOException {
        String current = startUrl;
        for (int i = 0; i < MAX_REDIRECTS; i++) {
            HttpURLConnection conn = (HttpURLConnection) new URL(current).openConnection();
            conn.setInstanceFollowRedirects(false);
            conn.setConnectTimeout(CONNECT_TIMEOUT_MS);
            conn.setReadTimeout(READ_TIMEOUT_MS);
            conn.setRequestProperty("User-Agent", "GHarvest-Android/1.0");
            int code = conn.getResponseCode();
            if (
                code == HttpURLConnection.HTTP_MOVED_PERM
                    || code == HttpURLConnection.HTTP_MOVED_TEMP
                    || code == HttpURLConnection.HTTP_SEE_OTHER
                    || code == 307
                    || code == 308
            ) {
                String location = conn.getHeaderField("Location");
                conn.disconnect();
                if (location == null || location.isEmpty()) {
                    throw new IOException("Model download redirect missing destination.");
                }
                current = new URL(new URL(current), location).toString();
                continue;
            }
            return conn;
        }
        throw new IOException("Too many redirects while downloading Kasa ASR pack.");
    }

    private float[] stopRecordingAndDrainSamples() {
        isRecording.set(false);
        Thread t;
        AudioRecord rec;
        synchronized (recordLock) {
            t = recordingThread;
            recordingThread = null;
            rec = audioRecord;
            audioRecord = null;
        }
        if (rec != null) {
            try {
                if (rec.getRecordingState() == AudioRecord.RECORDSTATE_RECORDING) {
                    rec.stop();
                }
            } catch (IllegalStateException ignored) {
                // ignore
            }
            rec.release();
        }
        if (t != null) {
            try {
                t.join(1000L);
            } catch (InterruptedException ignored) {
                Thread.currentThread().interrupt();
            }
        }
        synchronized (recordLock) {
            float[] result =
                capturedSamples != null && capturedLength > 0
                    ? Arrays.copyOf(capturedSamples, capturedLength)
                    : null;
            capturedSamples = null;
            capturedLength = 0;
            return result;
        }
    }

    private void stopRecordingInternal() {
        stopRecordingAndDrainSamples();
    }

    private float[] trimAndNormalize(float[] waveform) {
        if (waveform.length == 0) return waveform;
        double sum = 0.0;
        for (float v : waveform) sum += v;
        float mean = (float) (sum / waveform.length);
        float peak = 0f;
        for (int i = 0; i < waveform.length; i++) {
            waveform[i] -= mean;
            float abs = Math.abs(waveform[i]);
            if (abs > peak) peak = abs;
        }
        if (peak > 1e-5f) {
            float gain = Math.min(0.85f / peak, 20.0f);
            for (int i = 0; i < waveform.length; i++) {
                waveform[i] *= gain;
            }
        }
        int start = 0;
        int end = waveform.length - 1;
        while (start < end && Math.abs(waveform[start]) < 0.025f) start++;
        while (end > start && Math.abs(waveform[end]) < 0.025f) end--;
        int pad = 1600;
        start = Math.max(0, start - pad);
        end = Math.min(waveform.length, end + pad);
        return Arrays.copyOfRange(waveform, start, end);
    }

    private String decodeWithSherpa(float[] samples, String whisperLang) throws Exception {
        Object recognizer = getOrCreateRecognizer(whisperLang);
        Method createStream = recognizer.getClass().getMethod("createStream");
        Object stream = createStream.invoke(recognizer);
        try {
            Method acceptWaveform = stream.getClass().getMethod("acceptWaveform", float[].class, int.class);
            acceptWaveform.invoke(stream, samples, SAMPLE_RATE);

            Method decode = recognizer.getClass().getMethod("decode", stream.getClass());
            decode.invoke(recognizer, stream);

            Method getResult = recognizer.getClass().getMethod("getResult", stream.getClass());
            Object resultObj = getResult.invoke(recognizer, stream);
            Method getText = resultObj.getClass().getMethod("getText");
            Object text = getText.invoke(resultObj);
            return text == null ? "" : text.toString().trim();
        } finally {
            try {
                Method release = stream.getClass().getMethod("release");
                release.invoke(stream);
            } catch (Exception ignored) {
                // ignore
            }
        }
    }

    private Object getOrCreateRecognizer(String whisperLang) throws Exception {
        synchronized (recognizerLock) {
            if (sherpaRecognizer != null && whisperLang.equals(activeWhisperLang)) {
                return sherpaRecognizer;
            }
            releaseRecognizer();

            File dir = getModelDir();
            String encoderPath = new File(dir, ENCODER_NAME).getAbsolutePath();
            String decoderPath = new File(dir, DECODER_NAME).getAbsolutePath();
            String tokensPath = new File(dir, TOKENS_NAME).getAbsolutePath();

            Class<?> whisperCfgCls = Class.forName("com.k2fsa.sherpa.onnx.OfflineWhisperModelConfig");
            Constructor<?> whisperCtor = whisperCfgCls.getConstructor(
                String.class,
                String.class,
                String.class,
                String.class,
                int.class
            );
            Object whisperCfg = whisperCtor.newInstance(
                encoderPath,
                decoderPath,
                whisperLang,
                "transcribe",
                0
            );

            int optimalThreads = Math.min(
                4,
                Math.max(2, Runtime.getRuntime().availableProcessors() - 1)
            );
            Class<?> modelCfgCls = Class.forName("com.k2fsa.sherpa.onnx.OfflineModelConfig");
            Object modelCfg = modelCfgCls.getDeclaredConstructor().newInstance();
            modelCfgCls.getMethod("setWhisper", whisperCfgCls).invoke(modelCfg, whisperCfg);
            modelCfgCls.getMethod("setTokens", String.class).invoke(modelCfg, tokensPath);
            modelCfgCls.getMethod("setModelType", String.class).invoke(modelCfg, "whisper");
            modelCfgCls.getMethod("setNumThreads", int.class).invoke(modelCfg, optimalThreads);

            Class<?> recCfgCls = Class.forName("com.k2fsa.sherpa.onnx.OfflineRecognizerConfig");
            Object recCfg = recCfgCls.getDeclaredConstructor().newInstance();
            recCfgCls.getMethod("setModelConfig", modelCfgCls).invoke(recCfg, modelCfg);

            Class<?> recCls = Class.forName("com.k2fsa.sherpa.onnx.OfflineRecognizer");
            Constructor<?> assetCtor = null;
            for (Constructor<?> c : recCls.getConstructors()) {
                Class<?>[] p = c.getParameterTypes();
                if (p.length == 2 && p[1] == recCfgCls) {
                    assetCtor = c;
                    break;
                }
            }
            if (assetCtor == null) {
                throw new IllegalStateException("Unsupported sherpa-onnx OfflineRecognizer constructor.");
            }
            sherpaRecognizer = assetCtor.newInstance((Object) null, recCfg);
            activeWhisperLang = whisperLang;
            return sherpaRecognizer;
        }
    }

    private void warmupInBackground() {
        asrExecutor.execute(() -> {
            try {
                if (isSherpaRuntimeAvailable() && !areModelFilesPresent() && hasBundledModelAssets()) {
                    installBundledModelAssets();
                }
                if (isSherpaRuntimeAvailable() && areModelFilesPresent()) {
                    getOrCreateRecognizer("");
                }
            } catch (OutOfMemoryError oom) {
                releaseRecognizer();
            } catch (Exception ignored) {
                // Best-effort warmup; real transcribe will report errors cleanly.
            }
        });
    }

    private void releaseRecognizer() {
        synchronized (recognizerLock) {
            if (sherpaRecognizer != null) {
                try {
                    sherpaRecognizer.getClass().getMethod("release").invoke(sherpaRecognizer);
                } catch (Exception ignored) {
                    // ignore
                }
                sherpaRecognizer = null;
                activeWhisperLang = null;
            }
        }
    }

    private static String toHex(byte[] bytes) {
        char[] hex = new char[bytes.length * 2];
        final char[] alphabet = "0123456789abcdef".toCharArray();
        for (int i = 0; i < bytes.length; i++) {
            int v = bytes[i] & 0xFF;
            hex[i * 2] = alphabet[v >>> 4];
            hex[i * 2 + 1] = alphabet[v & 0x0F];
        }
        return new String(hex);
    }
}
