package com.shijieyulian.app;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.IBinder;
import android.text.TextUtils;
import android.util.Log;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.net.URLDecoder;

public class QuickAppBlocker {
    private static final String TAG = "QuickAppBlocker";

    public static void hookStartActivity() {
        try {
            Class<?> activityThreadClass = Class.forName("android.app.ActivityThread");
            Field currentActivityThreadField = activityThreadClass.getDeclaredField("sCurrentActivityThread");
            currentActivityThreadField.setAccessible(true);
            Object currentActivityThread = currentActivityThreadField.get(null);
            Field mInstrumentationField = activityThreadClass.getDeclaredField("mInstrumentation");
            mInstrumentationField.setAccessible(true);
            Instrumentation instrumentation = (Instrumentation) mInstrumentationField.get(currentActivityThread);
            if (instrumentation instanceof InstrumentationProxy) return;
            InstrumentationProxy instrumentationProxy = new InstrumentationProxy(instrumentation);
            mInstrumentationField.set(currentActivityThread, instrumentationProxy);
            Log.i(TAG, "hookStartActivity installed");
        } catch (Throwable e) {
            Log.w(TAG, "hookStartActivity failed", e);
        }
    }

    static class InstrumentationProxy extends Instrumentation {
        private final Instrumentation mInstrumentation;

        InstrumentationProxy(Instrumentation instrumentation) {
            mInstrumentation = instrumentation;
        }

        @Override
        public Activity newActivity(ClassLoader cl, String className, Intent intent)
                throws ClassNotFoundException, IllegalAccessException, InstantiationException {
            return mInstrumentation.newActivity(cl, className, intent);
        }

        private static boolean containsQuickAppScheme(String params) {
            if (TextUtils.isEmpty(params)) return false;
            return params.contains("hap://") || params.contains("hnquickapp://") || params.contains("hwfastapp://");
        }

        public static boolean isQuickApp(Intent intent) {
            if (intent == null) return false;
            Uri uri = intent.getData();
            String scheme = intent.getScheme();
            if (!TextUtils.isEmpty(scheme) && (scheme.startsWith("hap") || scheme.startsWith("hnquickapp") || scheme.startsWith("hwfastapp"))) {
                return true;
            }
            if (uri != null) {
                String host = uri.getHost();
                if (!TextUtils.isEmpty(scheme) && (scheme.startsWith("http") || scheme.startsWith("intent")) && !TextUtils.isEmpty(host) && host.startsWith("hapjs.org")) {
                    return true;
                }
                String query = uri.getQuery();
                if (!TextUtils.isEmpty(scheme) && (scheme.startsWith("hiapp") || scheme.startsWith("higame")) && !TextUtils.isEmpty(query)) {
                    if (query.contains("params=")) {
                        try {
                            String decode = URLDecoder.decode(query, "UTF-8");
                            if (containsQuickAppScheme(decode)) return true;
                        } catch (Exception e) {
                            e.printStackTrace();
                        }
                    }
                }
            }
            return false;
        }

        public ActivityResult execStartActivity(Context who, IBinder contextThread, IBinder token, Activity target,
                                                Intent intent, int requestCode, Bundle options) {
            try {
                if (intent != null) {
                    ComponentName component = intent.getComponent();
                    if (component != null) {
                        Log.i(TAG, "execStartActivity component=" + component.getClassName());
                    }
                    if (isQuickApp(intent)) {
                        Log.i(TAG, "blocked quick app intent: " + intent);
                        return null;
                    }
                }
                Method execStartActivityMethod = Instrumentation.class.getDeclaredMethod("execStartActivity",
                        Context.class, IBinder.class, IBinder.class, Activity.class,
                        Intent.class, int.class, Bundle.class);
                return (ActivityResult) execStartActivityMethod.invoke(mInstrumentation, who, contextThread, token, target,
                        intent, requestCode, options);
            } catch (Throwable e) {
                Log.w(TAG, "execStartActivity proxy failed, fallback", e);
                try {
                    Method execStartActivityMethod = Instrumentation.class.getDeclaredMethod("execStartActivity",
                            Context.class, IBinder.class, IBinder.class, Activity.class,
                            Intent.class, int.class, Bundle.class);
                    return (ActivityResult) execStartActivityMethod.invoke(mInstrumentation, who, contextThread, token, target,
                            intent, requestCode, options);
                } catch (Throwable t) {
                    Log.e(TAG, "fallback failed", t);
                    return null;
                }
            }
        }
    }
}
