package com.launcher3.launcher3_app;

import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.util.Base64;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Native Java bridge providing Launcher3-style app querying and launching
 * to the Flutter UI layer.
 */
public class LauncherBridge {
    private static final int ICON_SIZE_PX = 96;
    private final Context context;

    public LauncherBridge(Context context) {
        this.context = context;
    }

    /**
     * Queries all launchable applications installed on the Android device.
     */
    public List<Map<String, Object>> getInstalledApps() {
        PackageManager pm = context.getPackageManager();
        Intent mainIntent = new Intent(Intent.ACTION_MAIN, null);
        mainIntent.addCategory(Intent.CATEGORY_LAUNCHER);

        List<ResolveInfo> resolveInfos = pm.queryIntentActivities(mainIntent, 0);
        Collections.sort(resolveInfos, new Comparator<ResolveInfo>() {
            @Override
            public int compare(ResolveInfo a, ResolveInfo b) {
                CharSequence labelA = a.loadLabel(pm);
                CharSequence labelB = b.loadLabel(pm);
                return labelA.toString().compareToIgnoreCase(labelB.toString());
            }
        });

        List<Map<String, Object>> apps = new ArrayList<>();
        String selfPackage = context.getPackageName();

        for (ResolveInfo info : resolveInfos) {
            if (info.activityInfo == null) {
                continue;
            }
            String packageName = info.activityInfo.packageName;
            if (selfPackage.equals(packageName)) {
                continue;
            }

            Map<String, Object> appMap = new HashMap<>();
            appMap.put("title", info.loadLabel(pm).toString());
            appMap.put("packageName", packageName);
            appMap.put("iconBase64", encodeIconToBase64(info.loadIcon(pm)));
            apps.add(appMap);
        }

        return apps;
    }

    /**
     * Launches an installed application by its package name.
     */
    public boolean launchApp(String packageName) {
        if (packageName == null || packageName.isEmpty()) {
            return false;
        }
        PackageManager pm = context.getPackageManager();
        Intent launchIntent = pm.getLaunchIntentForPackage(packageName);
        if (launchIntent == null) {
            return false;
        }
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(launchIntent);
        return true;
    }

    /**
     * Opens a website URL using the default Android browser/handler.
     */
    public boolean openUrl(String url) {
        if (url == null || url.isEmpty()) {
            return false;
        }
        Intent browserIntent = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
        browserIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(browserIntent);
        return true;
    }

    private String encodeIconToBase64(Drawable drawable) {
        if (drawable == null) {
            return "";
        }
        Bitmap bitmap = drawableToBitmap(drawable);
        ByteArrayOutputStream outputStream = new ByteArrayOutputStream();
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, outputStream);
        byte[] bytes = outputStream.toByteArray();
        return Base64.encodeToString(bytes, Base64.NO_WRAP);
    }

    private Bitmap drawableToBitmap(Drawable drawable) {
        if (drawable instanceof BitmapDrawable) {
            BitmapDrawable bitmapDrawable = (BitmapDrawable) drawable;
            if (bitmapDrawable.getBitmap() != null) {
                return Bitmap.createScaledBitmap(
                    bitmapDrawable.getBitmap(),
                    ICON_SIZE_PX,
                    ICON_SIZE_PX,
                    true
                );
            }
        }
        Bitmap bitmap = Bitmap.createBitmap(ICON_SIZE_PX, ICON_SIZE_PX, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        drawable.setBounds(0, 0, canvas.getWidth(), canvas.getHeight());
        drawable.draw(canvas);
        return bitmap;
    }
}
