import SwiftUI
import UIKit

/// Gives iPad free-form windows a sensible floor so the library/detail layout
/// never collapses into an unusably small strip. Phone scenes ignore this.
struct SceneSizeConfigurator: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ConfiguratorController {
        ConfiguratorController()
    }

    func updateUIViewController(_ controller: ConfiguratorController, context: Context) {}

    final class ConfiguratorController: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            configure()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            configure()
        }

        private func configure() {
            guard UIDevice.current.userInterfaceIdiom == .pad,
                  let scene = view.window?.windowScene,
                  let restrictions = scene.sizeRestrictions else { return }
            let minimum = CGSize(width: 320, height: 480)
            if restrictions.minimumSize != minimum {
                restrictions.minimumSize = minimum
            }
        }
    }
}
