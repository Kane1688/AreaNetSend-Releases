import SwiftUI

/// Adapts the native rendering container to the application window.
struct KuiklyRenderViewPage: UIViewControllerRepresentable {
    let pageName: String
    let data: [String: Any]

    func makeUIViewController(context: Context) -> UINavigationController {
        let page = KuiklyRenderViewController(pageName: pageName, pageData: data)
        let navigation = UINavigationController(rootViewController: page)
        navigation.setNavigationBarHidden(true, animated: false)
        return navigation
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {
        guard let page = controller.viewControllers.first as? KuiklyRenderViewController,
              let dark = data["isNightMode"] as? Bool else { return }
        page.updateSystemAppearance(dark: dark)
    }
}
