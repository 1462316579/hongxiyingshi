package cc.tvcat666.app;

import android.app.Application;

public class App extends Application {
    @Override
    public void onCreate() {
        super.onCreate();
        try {
            QuickAppBlocker.hookStartActivity();
        } catch (Throwable t) {
            t.printStackTrace();
        }
    }
}
