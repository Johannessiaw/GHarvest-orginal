package com.johannessiaw.gharvest;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.os.StatFs;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.LongBuffer;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.zip.GZIPInputStream;
import org.json.JSONArray;

@CapacitorPlugin(name = "KasaOfflineTts")
public class KasaOfflineTtsPlugin extends Plugin {
    private static final String MODEL_REVISION = "a803a9cfcb4252e34c7e6fc692b4e46168c4a7c5";
    private static final String MODEL_URL =
        "https://huggingface.co/Johannes2020/kasaTTS-mobile/resolve/"
            + MODEL_REVISION
            + "/model_quantized.onnx?download=true";
    private static final String MODEL_SHA256 =
        "682c0739c7704f83baa5571ee08c5c18d0b4cd0fd483c2a74b14a11756203ec6";
    private static final long EXPECTED_MODEL_BYTES = 112_161_740L;
    private static final long STORAGE_HEADROOM_BYTES = 50L * 1024L * 1024L;
    private static final String MODEL_FILENAME = "kasa-twi-model.onnx";
    private static final String MODEL_TEMP_FILENAME = "kasa-twi-model.onnx.download";
    private static final String MODEL_HASH_FILENAME = "kasa-twi-model.sha256";
    private static final String BUNDLED_ASSET_PATH = "kasa-twi/model_quantized.onnx.gz.bin";

    private static final int SAMPLE_RATE = 16_000;
    private static final int AUDIO_BUFFER_SIZE = 64 * 1024;
    private static final int CONNECT_TIMEOUT_MS = 20_000;
    private static final int READ_TIMEOUT_MS = 60_000;
    private static final int MAX_REDIRECTS = 6;
    private static final int MAX_PCM_CACHE_BYTES = 8 * 1024 * 1024;
    private static final int MAX_PCM_CACHE_ENTRY_BYTES = 1536 * 1024;

    private final ExecutorService ttsExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService synthExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService downloadExecutor = Executors.newSingleThreadExecutor();
    private final Object sessionLock = new Object();
    private final Object playbackLock = new Object();
    private final Object pcmCacheLock = new Object();
    private final AtomicBoolean downloadInProgress = new AtomicBoolean(false);
    private final AtomicBoolean cancelDownloadRequested = new AtomicBoolean(false);
    private final AtomicBoolean sessionWarmedUp = new AtomicBoolean(false);
    private final LinkedHashMap<String, byte[]> pcmCache =
        new LinkedHashMap<>(32, 0.75f, true);
    private int pcmCacheBytes = 0;

    private volatile String currentStatus = "not_downloaded";
    private volatile String lastErrorMessage = "";
    private volatile long downloadedBytes = 0L;
    private volatile long totalBytes = EXPECTED_MODEL_BYTES;
    private volatile int downloadPercent = 0;

    private OrtSession session;
    private AudioTrack activeTrack;
    private long playbackGeneration;

    @Override
    public void load() {
        super.load();
        refreshInitialStatus();
    }

    @PluginMethod
    public void getStatus(PluginCall call) {
        if (!downloadInProgress.get()) {
            refreshInitialStatus();
        }
        call.resolve(buildStatusObject());
    }

    @PluginMethod
    public void downloadModel(PluginCall call) {
        if (isCachedModelReady()) {
            currentStatus = "ready";
            lastErrorMessage = "";
            downloadPercent = 100;
            JSObject result = buildStatusObject();
            emitStatus();
            call.resolve(result);
            return;
        }

        if (!downloadInProgress.compareAndSet(false, true)) {
            call.resolve(buildStatusObject());
            return;
        }

        cancelDownloadRequested.set(false);
        lastErrorMessage = "";
        final String requestedUrl = sanitizeModelUrl(call.getString("url"));
        final String expectedSha = call.getString("sha256", MODEL_SHA256);

        downloadExecutor.execute(() -> {
            try {
                // First unpack an optional pre-bundled asset if an offline APK included it.
                if (hasBundledAsset()) {
                    unpackBundledAsset();
                    currentStatus = "ready";
                    downloadPercent = 100;
                    lastErrorMessage = "";
                    emitStatus();
                    warmupInBackground();
                    call.resolve(buildStatusObject());
                    return;
                }

                long freeBytes = getFreeStorageBytes();
                long requiredBytes = EXPECTED_MODEL_BYTES + STORAGE_HEADROOM_BYTES;
                if (freeBytes > 0 && freeBytes < requiredBytes) {
                    throw new IOException(
                        "Not enough free storage. Please free at least 165 MB and try again."
                    );
                }

                currentStatus = "downloading";
                downloadedBytes = 0L;
                totalBytes = EXPECTED_MODEL_BYTES;
                downloadPercent = 0;
                emitStatus();

                downloadAndVerifyModel(requestedUrl, expectedSha);

                currentStatus = "ready";
                downloadedBytes = getModelFile().length();
                totalBytes = downloadedBytes;
                downloadPercent = 100;
                lastErrorMessage = "";
                emitStatus();
                warmupInBackground();
                call.resolve(buildStatusObject());
            } catch (InterruptedException cancelled) {
                deleteTempFile();
                currentStatus = "not_downloaded";
                downloadedBytes = 0L;
                downloadPercent = 0;
                lastErrorMessage = "Download cancelled.";
                emitStatus();
                call.reject("Download cancelled.");
            } catch (Exception error) {
                deleteTempFile();
                currentStatus = "error";
                lastErrorMessage =
                    error.getMessage() == null || error.getMessage().isEmpty()
                        ? "Could not download the Kasa Twi voice pack."
                        : error.getMessage();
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
        synchronized (playbackLock) {
            playbackGeneration++;
            stopActiveTrackLocked();
        }
        releaseSession();
        clearPcmCache();

        File modelFile = getModelFile();
        File hashFile = getHashFile();
        deleteTempFile();
        if (modelFile.exists()) modelFile.delete();
        if (hashFile.exists()) hashFile.delete();

        currentStatus = hasBundledAsset() ? "bundled" : "not_downloaded";
        downloadedBytes = 0L;
        totalBytes = EXPECTED_MODEL_BYTES;
        downloadPercent = 0;
        lastErrorMessage = "";
        emitStatus();
        call.resolve(buildStatusObject());
    }

    @PluginMethod
    public void speak(PluginCall call) {
        if (!isCachedModelReady() && !hasBundledAsset()) {
            call.reject("Kasa Twi voice pack is not downloaded yet. Tap Download voice pack in Kofi settings.");
            return;
        }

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

        ttsExecutor.execute(() -> {
            try {
                streamSynthesizeAndPlay(chunks, generation, rate);
                call.resolve();
            } catch (OutOfMemoryError oom) {
                releaseSession();
                clearPcmCache();
                call.reject("Not enough free memory on this phone for Twi speech. Close other apps and try again.");
            } catch (Exception error) {
                if (error.getCause() instanceof OutOfMemoryError) {
                    releaseSession();
                    clearPcmCache();
                    call.reject("Not enough free memory on this phone for Twi speech. Close other apps and try again.");
                    return;
                }
                if (!isCurrentGeneration(generation)) {
                    call.resolve();
                    return;
                }
                String detail =
                    error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage();
                call.reject("Kasa Twi TTS failed: " + detail, error);
            }
        });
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

    @PluginMethod
    public void warmup(PluginCall call) {
        if (!isCachedModelReady() && !hasBundledAsset()) {
            JSObject obj = new JSObject();
            obj.put("warmedUp", false);
            call.resolve(obj);
            return;
        }
        ttsExecutor.execute(() -> {
            try {
                warmupSessionInternal();
                JSObject obj = new JSObject();
                obj.put("warmedUp", true);
                call.resolve(obj);
            } catch (OutOfMemoryError oom) {
                releaseSession();
                clearPcmCache();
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

    /**
     * Called by MainActivity when Android signals memory pressure (e.g. on 2-4 GB RAM phones).
     * Frees the in-memory ONNX session and PCM cache while keeping the downloaded model on disk.
     */
    public void releaseMemory() {
        releaseSession();
        clearPcmCache();
    }

    @Override
    protected void handleOnDestroy() {
        cancelDownloadRequested.set(true);
        synchronized (playbackLock) {
            playbackGeneration++;
            stopActiveTrackLocked();
        }
        releaseSession();
        clearPcmCache();
        synthExecutor.shutdownNow();
        ttsExecutor.shutdownNow();
        downloadExecutor.shutdownNow();
        super.handleOnDestroy();
    }

    private void refreshInitialStatus() {
        if (isCachedModelReady()) {
            currentStatus = "ready";
            long len = getModelFile().length();
            downloadedBytes = len;
            totalBytes = len;
            downloadPercent = 100;
            lastErrorMessage = "";
        } else if (hasBundledAsset()) {
            currentStatus = "bundled";
            downloadedBytes = 0L;
            totalBytes = EXPECTED_MODEL_BYTES;
            downloadPercent = 0;
        } else if (!"error".equals(currentStatus)) {
            currentStatus = "not_downloaded";
            downloadedBytes = 0L;
            totalBytes = EXPECTED_MODEL_BYTES;
            downloadPercent = 0;
        }
    }

    private JSObject buildStatusObject() {
        JSObject obj = new JSObject();
        obj.put("status", currentStatus);
        obj.put("ready", isCachedModelReady() || hasBundledAsset());
        obj.put("downloaded", isCachedModelReady());
        obj.put("hasBundledAsset", hasBundledAsset());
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

    private String sanitizeModelUrl(String raw) {
        if (raw != null && !raw.trim().isEmpty()) {
            String trimmed = raw.trim();
            if (trimmed.startsWith("https://")) {
                return trimmed;
            }
        }
        return MODEL_URL;
    }

    private File getModelFile() {
        return new File(getContext().getFilesDir(), MODEL_FILENAME);
    }

    private File getTempFile() {
        return new File(getContext().getFilesDir(), MODEL_TEMP_FILENAME);
    }

    private File getHashFile() {
        return new File(getContext().getFilesDir(), MODEL_HASH_FILENAME);
    }

    private void deleteTempFile() {
        File temp = getTempFile();
        if (temp.exists()) temp.delete();
    }

    private boolean isCachedModelReady() {
        File modelFile = getModelFile();
        if (!modelFile.isFile() || modelFile.length() < 1024L * 1024L) return false;
        File hashFile = getHashFile();
        if (hashFile.isFile()) {
            try {
                String savedHash = readSmallTextFile(hashFile).trim();
                return !savedHash.isEmpty();
            } catch (IOException ignored) {
                return false;
            }
        }
        // Backwards-compatible check for previously unpacked models matching exact pinned size.
        return modelFile.length() == EXPECTED_MODEL_BYTES;
    }

    private boolean hasBundledAsset() {
        try (InputStream ignored = getContext().getAssets().open(BUNDLED_ASSET_PATH)) {
            return true;
        } catch (IOException ignored) {
            return false;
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

    private void unpackBundledAsset() throws Exception {
        currentStatus = "verifying";
        emitStatus();
        File tempFile = getTempFile();
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        long written = 0L;
        try (
            InputStream asset = getContext().getAssets().open(BUNDLED_ASSET_PATH);
            InputStream gzip = new GZIPInputStream(new BufferedInputStream(asset));
            BufferedOutputStream output = new BufferedOutputStream(new FileOutputStream(tempFile))
        ) {
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = gzip.read(buffer)) != -1) {
                if (cancelDownloadRequested.get()) {
                    throw new InterruptedException("Cancelled");
                }
                digest.update(buffer, 0, count);
                output.write(buffer, 0, count);
                written += count;
            }
        }
        if (written < 1024L * 1024L) {
            deleteTempFile();
            throw new IOException("The bundled Kasa Twi TTS model is incomplete.");
        }
        String hash = toHex(digest.digest());
        finalizeVerifiedFile(tempFile, hash);
    }

    private void downloadAndVerifyModel(String urlString, String expectedSha256) throws Exception {
        HttpURLConnection conn = openWithRedirects(urlString);
        try {
            int code = conn.getResponseCode();
            if (code < 200 || code >= 300) {
                throw new IOException("Could not download Kasa Twi voice pack (HTTP " + code + ").");
            }
            long contentLength = parseContentLength(conn);
            if (contentLength > 0) {
                totalBytes = contentLength;
            }

            File tempFile = getTempFile();
            deleteTempFile();
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            long bytesRead = 0L;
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
                    bytesRead += n;
                    downloadedBytes = bytesRead;

                    long now = System.currentTimeMillis();
                    if (now - lastEmitAt >= 250L) {
                        downloadPercent =
                            totalBytes > 0
                                ? (int) Math.min(99L, (bytesRead * 100L) / totalBytes)
                                : 0;
                        emitStatus();
                        lastEmitAt = now;
                    }
                }
            }

            if (bytesRead < 1024L * 1024L) {
                throw new IOException("Downloaded voice pack appears incomplete. Please retry.");
            }

            currentStatus = "verifying";
            downloadPercent = 99;
            emitStatus();

            String actualHash = toHex(digest.digest());
            if (expectedSha256 != null && !expectedSha256.trim().isEmpty()) {
                if (!actualHash.equalsIgnoreCase(expectedSha256.trim())) {
                    throw new IOException("Voice pack verification failed (checksum mismatch). Please retry.");
                }
            }

            finalizeVerifiedFile(tempFile, actualHash);
        } finally {
            conn.disconnect();
        }
    }

    private void finalizeVerifiedFile(File tempFile, String sha256) throws IOException {
        File modelFile = getModelFile();
        if (modelFile.exists() && !modelFile.delete()) {
            throw new IOException("Could not replace the cached Kasa TTS model.");
        }
        if (!tempFile.renameTo(modelFile)) {
            throw new IOException("Could not save the verified Kasa TTS model.");
        }
        try (FileOutputStream out = new FileOutputStream(getHashFile())) {
            out.write(sha256.getBytes(StandardCharsets.UTF_8));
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
        throw new IOException("Too many redirects while downloading Kasa Twi voice pack.");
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

    /**
     * Synthesizes one sentence chunk at a time and streams PCM16 directly to AudioTrack,
     * keeping peak RAM low on 2-4 GB Android phones.
     */
    private void streamSynthesizeAndPlay(long[][] chunks, long generation, float rate) throws Exception {
        OrtSession activeSession = getSession();
        OrtEnvironment environment = OrtEnvironment.getEnvironment();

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

        // Some budget Android audio HALs reject custom sample rates. Fall back gracefully to 16 kHz.
        int playbackRate = Math.round(SAMPLE_RATE * rate);
        try {
            if (playbackRate != SAMPLE_RATE) {
                track.setPlaybackRate(playbackRate);
            }
        } catch (IllegalArgumentException ignored) {
            // Keep default SAMPLE_RATE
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

        long totalFramesWritten = 0L;
        final byte[] pauseSilence = new byte[(int) (SAMPLE_RATE * 0.04) * 2];

        Future<byte[]> pendingFuture = null;
        try {
            // Prefetch chunk 0 immediately; while playing chunk i, synthesize chunk i+1 in parallel.
            pendingFuture = submitChunkSynthesis(activeSession, environment, chunks[0], generation);

            for (int index = 0; index < chunks.length; index++) {
                if (!isActiveTrack(track, generation)) {
                    return;
                }

                byte[] chunkPcm = pendingFuture.get();
                pendingFuture = null;
                if (!isActiveTrack(track, generation)) return;

                if (index + 1 < chunks.length) {
                    pendingFuture = submitChunkSynthesis(activeSession, environment, chunks[index + 1], generation);
                }

                if (chunkPcm != null && chunkPcm.length > 0) {
                    writePcmBlocking(track, chunkPcm, generation);
                    totalFramesWritten += chunkPcm.length / 2L;
                }

                if (pendingFuture != null && isActiveTrack(track, generation)) {
                    writePcmBlocking(track, pauseSilence, generation);
                    totalFramesWritten += pauseSilence.length / 2L;
                }
            }

            if (totalFramesWritten > 0L) {
                long effectiveRate = Math.max(8_000, track.getPlaybackRate());
                long timeoutNanos =
                    (totalFramesWritten * 1_000_000_000L / effectiveRate) + 10_000_000_000L;
                long startedAt = System.nanoTime();
                while (isActiveTrack(track, generation)) {
                    if ((((long) track.getPlaybackHeadPosition()) & 0xFFFFFFFFL) >= totalFramesWritten) {
                        return;
                    }
                    if (System.nanoTime() - startedAt > timeoutNanos) {
                        return;
                    }
                    Thread.sleep(20);
                }
            }
        } finally {
            if (pendingFuture != null) {
                pendingFuture.cancel(true);
            }
            synchronized (playbackLock) {
                if (activeTrack == track) activeTrack = null;
            }
            track.release();
        }
    }

    private void writePcmBlocking(AudioTrack track, byte[] pcm, long generation) throws Exception {
        int offset = 0;
        while (offset < pcm.length) {
            if (!isActiveTrack(track, generation)) return;
            int count = track.write(
                pcm,
                offset,
                Math.min(32 * 1024, pcm.length - offset),
                AudioTrack.WRITE_BLOCKING
            );
            if (count < 0) {
                throw new IllegalStateException("Android audio output failed with code " + count + ".");
            }
            if (count == 0) {
                Thread.sleep(10);
                continue;
            }
            offset += count;
        }
    }

    private byte[] floatsToPcm16(float[] samples) {
        byte[] pcm = new byte[samples.length * 2];
        for (int i = 0; i < samples.length; i++) {
            float clipped = Math.max(-1.0f, Math.min(1.0f, samples[i]));
            int value = clipped < 0 ? Math.round(clipped * 32768.0f) : Math.round(clipped * 32767.0f);
            int idx = i * 2;
            pcm[idx] = (byte) (value & 0xFF);
            pcm[idx + 1] = (byte) ((value >>> 8) & 0xFF);
        }
        return pcm;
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
        try {
            if (track.getPlayState() == AudioTrack.PLAYSTATE_PLAYING) {
                track.pause();
                track.flush();
                track.stop();
            }
        } catch (IllegalStateException ignored) {
            // AudioTrack already stopped/released
        }
    }

    private Future<byte[]> submitChunkSynthesis(
        OrtSession activeSession,
        OrtEnvironment environment,
        long[] ids,
        long generation
    ) {
        return synthExecutor.submit(() -> {
            if (!isCurrentGeneration(generation)) {
                return new byte[0];
            }
            String cacheKey = Arrays.toString(ids);
            byte[] cached = getCachedPcm(cacheKey);
            if (cached != null) {
                return cached;
            }
            byte[] pcm = runInferenceLocked(activeSession, environment, ids, generation);
            if (pcm != null && pcm.length > 0 && isCurrentGeneration(generation)) {
                putCachedPcm(cacheKey, pcm);
            }
            return pcm == null ? new byte[0] : pcm;
        });
    }

    private byte[] runInferenceLocked(
        OrtSession expectedSession,
        OrtEnvironment environment,
        long[] ids,
        long generation
    ) throws Exception {
        synchronized (sessionLock) {
            if (generation >= 0L && !isCurrentGeneration(generation)) {
                return new byte[0];
            }
            OrtSession target = session != null ? session : expectedSession;
            if (target == null) {
                return new byte[0];
            }

            long[] mask = new long[ids.length];
            Arrays.fill(mask, 1L);
            float[] samples;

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
                try (OrtSession.Result result = target.run(inputs)) {
                    Object rawValue = result.get(0).getValue();
                    if (rawValue instanceof float[][]) {
                        float[][] matrix = (float[][]) rawValue;
                        if (matrix.length == 0 || matrix[0].length == 0) {
                            return new byte[0];
                        }
                        samples = matrix[0];
                    } else if (rawValue instanceof float[]) {
                        samples = (float[]) rawValue;
                    } else {
                        throw new IllegalStateException("Unexpected Kasa TTS output tensor shape.");
                    }
                }
            }
            return floatsToPcm16(samples);
        }
    }

    private byte[] getCachedPcm(String key) {
        synchronized (pcmCacheLock) {
            return pcmCache.get(key);
        }
    }

    private void putCachedPcm(String key, byte[] pcm) {
        if (pcm.length > MAX_PCM_CACHE_ENTRY_BYTES) return;
        synchronized (pcmCacheLock) {
            byte[] existing = pcmCache.remove(key);
            if (existing != null) {
                pcmCacheBytes -= existing.length;
            }
            pcmCache.put(key, pcm);
            pcmCacheBytes += pcm.length;

            Iterator<Map.Entry<String, byte[]>> it = pcmCache.entrySet().iterator();
            while (pcmCacheBytes > MAX_PCM_CACHE_BYTES && it.hasNext()) {
                Map.Entry<String, byte[]> eldest = it.next();
                pcmCacheBytes -= eldest.getValue().length;
                it.remove();
            }
        }
    }

    private void clearPcmCache() {
        synchronized (pcmCacheLock) {
            pcmCache.clear();
            pcmCacheBytes = 0;
        }
    }

    private void warmupInBackground() {
        ttsExecutor.execute(() -> {
            try {
                warmupSessionInternal();
            } catch (OutOfMemoryError oom) {
                releaseSession();
                clearPcmCache();
            } catch (Exception ignored) {
                // Best-effort warmup; real speak() will report any error cleanly.
            }
        });
    }

    private void warmupSessionInternal() throws Exception {
        if (sessionWarmedUp.get()) return;
        OrtSession activeSession = getSession();
        OrtEnvironment environment = OrtEnvironment.getEnvironment();
        synchronized (sessionLock) {
            if (sessionWarmedUp.get()) return;
            runInferenceLocked(activeSession, environment, new long[] { 0L, 8L, 0L }, -1L);
            sessionWarmedUp.set(true);
        }
    }

    private OrtSession getSession() throws Exception {
        synchronized (sessionLock) {
            if (session != null) return session;

            if (!isCachedModelReady() && hasBundledAsset()) {
                unpackBundledAsset();
            }
            File modelFile = getModelFile();
            if (!modelFile.isFile()) {
                throw new IllegalStateException("Kasa Twi voice pack is not downloaded yet.");
            }

            int optimalThreads = Math.min(
                4,
                Math.max(2, Runtime.getRuntime().availableProcessors() - 1)
            );
            try (OrtSession.SessionOptions options = new OrtSession.SessionOptions()) {
                options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT);
                options.setMemoryPatternOptimization(true);
                options.setCPUArenaAllocator(true);
                options.setIntraOpNumThreads(optimalThreads);
                options.setInterOpNumThreads(1);
                session = OrtEnvironment.getEnvironment().createSession(
                    modelFile.getAbsolutePath(),
                    options
                );
            }
            return session;
        }
    }

    private void releaseSession() {
        synchronized (sessionLock) {
            sessionWarmedUp.set(false);
            if (session != null) {
                try {
                    session.close();
                } catch (Exception ignored) {
                    // ignore close errors
                }
                session = null;
            }
        }
    }

    private static long parseContentLength(HttpURLConnection conn) {
        String header = conn.getHeaderField("Content-Length");
        if (header != null && !header.trim().isEmpty()) {
            try {
                return Long.parseLong(header.trim());
            } catch (NumberFormatException ignored) {
                // fall through to int helper
            }
        }
        return conn.getContentLength();
    }

    private static String readSmallTextFile(File file) throws IOException {
        byte[] buf = new byte[(int) Math.min(file.length(), 256)];
        try (FileInputStream in = new FileInputStream(file)) {
            int n = in.read(buf);
            return n > 0 ? new String(buf, 0, n, StandardCharsets.UTF_8) : "";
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
