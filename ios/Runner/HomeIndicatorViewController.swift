import Flutter
import UIKit

/// The app's view controller: the Dart side tells it, by the
/// `battle_team/home_indicator` channel, to hide the home indicator, the line
/// at the bottom of the screen, which fades out after a few seconds without a
/// touch and comes back on the next one.
class HomeIndicatorViewController: FlutterViewController {
  private var hidesHomeIndicator = false

  override var prefersHomeIndicatorAutoHidden: Bool {
    return hidesHomeIndicator
  }

  func hideHomeIndicator(_ hide: Bool) {
    hidesHomeIndicator = hide
    setNeedsUpdateOfHomeIndicatorAutoHidden()
  }
}
