package org.openadb.manager;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.os.Looper;
import android.util.Base64;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.PrintWriter;
import org.json.JSONObject;

/**
 * One-shot, read-only package catalog for an authorized ADB shell. No application, service, network
 * connection or persistent storage.
 */
public final class Catalog {
  private static Context context() throws ReflectiveOperationException {
    // app_process has no Application. Obtain its framework context.
    Class<?> thread = Class.forName("android.app.ActivityThread");
    Object main = thread.getMethod("systemMain").invoke(null);

    return (Context) thread.getMethod("getSystemContext").invoke(main);
  }

  private static String icon(PackageManager pm, ApplicationInfo info) {
    Drawable drawable = info.loadIcon(pm);

    if (drawable == null) {
      return null;
    }

    Bitmap image = Bitmap.createBitmap(72, 72, Bitmap.Config.ARGB_8888);

    try {
      drawable.setBounds(0, 0, 72, 72);
      drawable.draw(new Canvas(image));
      ByteArrayOutputStream bytes = new ByteArrayOutputStream();
      image.compress(Bitmap.CompressFormat.PNG, 100, bytes);

      return Base64.encodeToString(bytes.toByteArray(), Base64.NO_WRAP);
    } finally {
      image.recycle();
    }
  }

  private static long size(ApplicationInfo info) {
    if (info.sourceDir == null) {
      return 0;
    }

    long bytes = new File(info.sourceDir).length();

    if (info.splitSourceDirs != null) {
      for (String path : info.splitSourceDirs) {
        bytes += new File(path).length();
      }
    }

    return bytes;
  }

  // Keep the API 24 overloads for older devices, including prepareMainLooper().
  @SuppressWarnings("deprecation")
  public static void main(String[] args) throws Exception {
    Looper.prepareMainLooper();
    PackageManager pm = context().getPackageManager();
    PrintWriter out = new PrintWriter(System.out, true);
    int flags =
        PackageManager.MATCH_DISABLED_COMPONENTS | PackageManager.MATCH_UNINSTALLED_PACKAGES;

    for (PackageInfo pkg : pm.getInstalledPackages(flags)) {
      ApplicationInfo info = pkg.applicationInfo;

      if (info == null) {
        continue;
      }

      JSONObject row = new JSONObject();
      row.put("id", pkg.packageName);
      row.put("version", pkg.versionName);
      row.put("bytes", size(info));

      try {
        row.put("label", info.loadLabel(pm).toString());
        row.put("icon", icon(pm, info));
      } catch (RuntimeException ignored) {
        // Some overlays and removed packages have no readable resources.
      }

      out.println(row.toString());
    }
  }
}
