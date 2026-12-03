package android.support.v4.content;

/**
 * Compatibility shim for ByteDance open_ad_sdk.
 *
 * open_ad_sdk_7.7.1.6 declares com.bytedance.sdk.openadsdk.TTFileProvider
 * extending android.support.v4.content.FileProvider. The app migrated to
 * AndroidX, so alias the legacy support class to androidx.core.content.FileProvider
 * to prevent ContentProvider ClassNotFoundException at app startup.
 */
public class FileProvider extends androidx.core.content.FileProvider {
    public FileProvider() {
        super();
    }
}
