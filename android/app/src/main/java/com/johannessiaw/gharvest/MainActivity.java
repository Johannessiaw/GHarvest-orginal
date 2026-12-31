package com.johannessiaw.gharvest;

import android.content.ComponentCallbacks2;
import android.os.Bundle;
import com.getcapacitor.BridgeActivity;
import com.getcapacitor.PluginHandle;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(KasaOfflineTtsPlugin.class);
        registerPlugin(KasaOfflineAsrPlugin.class);
        super.onCreate(savedInstanceState);
    }

    @Override
    public void onTrimMemory(int level) {
        super.onTrimMemory(level);
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) {
            releaseVoiceModelMemory();
        }
    }

    @Override
    public void onLowMemory() {
        super.onLowMemory();
        releaseVoiceModelMemory();
    }

    private void releaseVoiceModelMemory() {
        if (getBridge() == null) return;
        PluginHandle ttsHandle = getBridge().getPlugin("KasaOfflineTts");
        if (ttsHandle != null && ttsHandle.getInstance() instanceof KasaOfflineTtsPlugin) {
            ((KasaOfflineTtsPlugin) ttsHandle.getInstance()).releaseMemory();
        }
        PluginHandle asrHandle = getBridge().getPlugin("KasaOfflineAsr");
        if (asrHandle != null && asrHandle.getInstance() instanceof KasaOfflineAsrPlugin) {
            ((KasaOfflineAsrPlugin) asrHandle.getInstance()).releaseMemory();
        }
    }
}
