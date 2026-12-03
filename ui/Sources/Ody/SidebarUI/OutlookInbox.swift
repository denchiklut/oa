import Foundation

typealias OutlookInbox = OutlookPreview<OutlookMailAPI>

enum OutlookMailAPI: OutlookPreviewSource {
    static let service = OutlookService.mail

    static func fetch(mailbox: OutlookMailbox, token: String) async throws -> [MailMessage] {
        var url = URLComponents(string: "https://graph.microsoft.com/v1.0/me/mailFolders/inbox/messages")!
        url.queryItems = [
            .init(name: "$filter", value: "isRead eq false"),
            .init(name: "$select", value: "id,createdDateTime,sender,subject,bodyPreview,webLink"),
            .init(name: "$top", value: "25"),
        ]
        let data = try await OutlookAuthorization.get(url.url!, token: token)
        let page = try JSONDecoder().decode(MessagePage.self, from: data)
        return page.value.compactMap { item in
            guard let link = URL(string: item.webLink), mailbox.allows(link),
                let date =
                    (try? Date(item.createdDateTime, strategy: .iso8601.time(includingFractionalSeconds: true)))
                    ?? (try? Date(item.createdDateTime, strategy: .iso8601))
            else { return nil }
            return MailMessage(
                id: item.id, subject: item.subject,
                senders: item.sender?.emailAddress.name
                    ?? item.sender?.emailAddress.address ?? "", summary: item.bodyPreview ?? "", date: date,
                url: link)
        }
    }

    private struct MessagePage: Decodable {
        let value: [Message]
        struct Message: Decodable {
            let id, createdDateTime, subject, webLink: String
            let bodyPreview: String?
            let sender: Sender?
            struct Sender: Decodable { let emailAddress: Address }
            struct Address: Decodable { let name, address: String? }
        }
    }
}
