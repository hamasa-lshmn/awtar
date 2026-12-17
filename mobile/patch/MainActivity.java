package com.hamasalshmn.awtar;

import android.Manifest;
import android.content.pm.PackageManager;
import android.os.Bundle;

import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.getcapacitor.BridgeActivity;

/**
 * Capacitor host activity for Awtar.
 *
 * Two things are needed for the tuner to work inside the APK, and neither is on by default:
 *  1. the RECORD_AUDIO permission in AndroidManifest.xml (the workflow adds it), and
 *  2. the runtime permission grant, which is requested here on first launch.
 *
 * Capacitor's BridgeWebChromeClient answers the WebView's onPermissionRequest for
 * RESOURCE_AUDIO_CAPTURE once the app holds RECORD_AUDIO. This must still be confirmed on a
 * real device: if the tuner stays silent in the APK, the next step is a custom WebChromeClient
 * that grants PermissionRequest.RESOURCE_AUDIO_CAPTURE explicitly.
 */
public class MainActivity extends BridgeActivity {
    private static final int MIC_REQUEST = 4711;

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
                != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(
                    this,
                    new String[] { Manifest.permission.RECORD_AUDIO },
                    MIC_REQUEST);
        }
    }
}
