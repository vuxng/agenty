import SwiftUI
import UsageCore

struct AccountCaption: View {
    private let organization: String?
    private let email: String?

    init?(_ snapshot: UsageSnapshot?, showEmail: Bool) {
        organization = snapshot?.organizationName
        email = showEmail ? snapshot?.accountEmail : nil
        guard organization != nil || email != nil else { return nil }
    }

    var body: some View {
        let parts = [organization, email].compactMap { $0 }
        HStack(spacing: 0) {
            if let organization {
                Text(organization)
                    .truncationMode(.tail)
                    .layoutPriority(1)
            }
            if let email {
                Text((organization == nil ? "" : " · ") + email)
                    .truncationMode(.middle)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .help(parts.joined(separator: " · "))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(parts.joined(separator: ", ")))
    }
}
