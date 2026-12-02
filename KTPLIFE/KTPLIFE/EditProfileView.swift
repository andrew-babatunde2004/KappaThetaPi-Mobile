import SwiftUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss

    let apiService: KTPAPIService
    let onSaved: (UserProfile) -> Void

    @State private var firstName: String
    @State private var lastName: String
    @State private var major: String
    @State private var graduationYear: String
    @State private var pledgeClass: String
    @State private var hasBirthDate: Bool
    @State private var birthDate: Date
    @State private var phone: String
    @State private var email: String
    @State private var personalEmail: String
    @State private var linkedinURL: String
    @State private var aboutMe: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(profile: UserProfile, apiService: KTPAPIService, onSaved: @escaping (UserProfile) -> Void) {
        self.apiService = apiService
        self.onSaved = onSaved
        _firstName = State(initialValue: profile.firstName ?? "")
        _lastName = State(initialValue: profile.lastName ?? "")
        _major = State(initialValue: profile.major ?? "")
        _graduationYear = State(initialValue: profile.graduationYear ?? "")
        _pledgeClass = State(initialValue: profile.pledgeClass ?? "")
        let parsedBirthDate = Self.parseBirthDate(profile.dateOfBirth)
        _hasBirthDate = State(initialValue: parsedBirthDate != nil)
        _birthDate = State(initialValue: parsedBirthDate ?? .now)
        _phone = State(initialValue: profile.phone ?? "")
        _email = State(initialValue: profile.email ?? "")
        _personalEmail = State(initialValue: profile.personalEmail ?? "")
        _linkedinURL = State(initialValue: profile.linkedinURL ?? "")
        _aboutMe = State(initialValue: profile.aboutMe ?? "")
    }

    var body: some View {
        Form {
            Section("Personal") {
                TextField("First name", text: $firstName)
                    .textContentType(.givenName)
                TextField("Last name", text: $lastName)
                    .textContentType(.familyName)
                Toggle("Add birth date", isOn: $hasBirthDate)
                if hasBirthDate {
                    DatePicker("Date of birth", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                }
            }

            Section("School") {
                TextField("Major or program", text: $major)
                TextField("Graduation year", text: $graduationYear)
                    .keyboardType(.numberPad)
                TextField("Pledge class", text: $pledgeClass)
            }

            Section("Contact") {
                TextField("Phone number", text: $phone)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
                TextField("UGA email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Personal email", text: $personalEmail)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("LinkedIn URL", text: $linkedinURL)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section("About me") {
                TextEditor(text: $aboutMe)
                    .frame(minHeight: 100)
                    .accessibilityLabel("About me")
                    .onChange(of: aboutMe) { _, value in
                        if value.count > 600 { aboutMe = String(value.prefix(600)) }
                    }
                Text("\(aboutMe.count)/600")
                    .font(AppFont.caption())
                    .foregroundStyle(AppSystemColor.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

        }
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isSaving ? "Saving..." : "Save") {
                    Task { await save() }
                }
                .disabled(isSaving)
            }
        }
        .tint(AppSystemColor.primaryLabel)
        .scrollContentBackground(.hidden)
        .background(AppSystemColor.background)
        .alert("Check your profile", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please review your details.")
        }
    }

    @MainActor
    private func save() async {
        guard !isSaving else { return }
        if let year = graduationYear.nonEmptyTrimmed,
           year.count != 4 || Int(year) == nil {
            errorMessage = "Enter a four-digit graduation year."
            return
        }
        for (label, address) in [("UGA email", email), ("Personal email", personalEmail)] {
            if let value = address.nonEmptyTrimmed,
               !Self.isPlausibleEmail(value) {
                errorMessage = "Enter a valid \(label.lowercased()) address."
                return
            }
        }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        let request = UpdateUserProfileRequest(
            preferredName: nil,
            firstName: firstName.nonEmptyTrimmed,
            lastName: lastName.nonEmptyTrimmed,
            dateOfBirth: hasBirthDate ? birthDate.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash)) : nil,
            major: major.nonEmptyTrimmed,
            graduationDate: graduationYear.nonEmptyTrimmed,
            phone: phone.nonEmptyTrimmed,
            email: email.nonEmptyTrimmed,
            personalEmail: personalEmail.nonEmptyTrimmed,
            linkedinURL: linkedinURL.nonEmptyTrimmed,
            pledgeClass: pledgeClass.nonEmptyTrimmed,
            aboutMe: aboutMe.nonEmptyTrimmed
        )

        do {
            let updated = try await apiService.updateCurrentUserProfile(request)
            onSaved(updated)
            dismiss()
        } catch {
            errorMessage = "Could not save your profile. \(error.localizedDescription)"
        }
    }

    private static func parseBirthDate(_ rawValue: String?) -> Date? {
        guard let rawValue else { return nil }
        let parts = rawValue.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func isPlausibleEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
    }
}

#Preview("Edit Profile · Light") {
    NavigationStack {
        EditProfileView(profile: .preview, apiService: KTPAPIService()) { _ in }
    }
    .preferredColorScheme(.light)
}

#Preview("Edit Profile · Dark") {
    NavigationStack {
        EditProfileView(profile: .preview, apiService: KTPAPIService()) { _ in }
    }
    .preferredColorScheme(.dark)
}
