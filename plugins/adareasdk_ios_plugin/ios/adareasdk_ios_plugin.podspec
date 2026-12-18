#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint adareasdk_ios_plugin.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'adareasdk_ios_plugin'
  s.version          = '1.0.1'
  s.summary          = 'A new Flutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.platform = :ios, '12.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }

    #需要依赖的系统frameworks
  s.frameworks = 'UIKit','Foundation','Accelerate','AdSupport','AppTrackingTransparency','AudioToolbox','AVFoundation','CoreGraphics','CoreImage','CoreLocation','CoreMedia','CoreMotion','CoreTelephony','CoreML','CoreText','ImageIO','JavaScriptCore','MapKit','MediaPlayer','MobileCoreServices','QuartzCore','Security','StoreKit','SystemConfiguration','WebKit','DeviceCheck'
  #需要依赖的系统静态库
  s.libraries = 'bz2','c++','iconv','resolv.9','sqlite3','xml2','z','c++abi'
  s.requires_arc = true
  s.pod_target_xcconfig = { 'VALID_ARCHS' => 'x86_64 armv7 arm64 i386' }
  #第三方库
  s.dependency 'GDTMobSDK', '4.15.22'
  s.dependency 'Ads-CN-Beta/CSJMediation', '6.7.0.3'
  s.dependency 'MSMobAdSDK/MS', '2.6.0.3'
  s.dependency 'AdAreaSDK', '1.0.1'
  s.dependency 'BaiduMobAdSDK', '5.373'
  s.dependency 'SigmobAd-iOS', '4.17.0'
  s.ios.vendored_frameworks = 'Frameworks/KSAdSDK/KSAdSDK.xcframework'

end
