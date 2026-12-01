import SwiftUI

// MARK: - Splash

/// The door swings open, Pip says hello, then the app moves on. Tap to skip.
struct SplashView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var finished = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "7A5CC8"), Color(hex: "4A3282")], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                ZStack {
                    PipView(mood: .cheer, size: 140)
                        .scaleEffect(open ? 1 : 0.6)
                        .opacity(open ? 1 : 0)
                    DoorShape()
                        .frame(width: 170, height: 240)
                        .rotation3DEffect(.degrees(open ? -80 : 0), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.2)
                }
                .frame(width: 190, height: 250)

                VStack(spacing: 8) {
                    Text("Harmony")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                    Text("Opening the door to your home…")
                        .font(.system(.headline, design: .rounded))
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
            }

            VStack {
                Spacer()
                Text("Tap to skip")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 24)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: finish)
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(reduceMotion ? .none : .spring(duration: 0.9, bounce: 0.25)) { open = true }
            try? await Task.sleep(for: .milliseconds(1500))
            finish()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens Harmony")
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        session.finishSplash()
    }
}

/// The orange front door from the web splash.
private struct DoorShape: View {
    var body: some View {
        ZStack {
            UnevenRoundedRectangle(topLeadingRadius: 85, topTrailingRadius: 85)
                .fill(Color(hex: "6B3E1F"))
            UnevenRoundedRectangle(topLeadingRadius: 75, topTrailingRadius: 75)
                .fill(LinearGradient(colors: [Color(hex: "F08A6A"), Color(hex: "E86A55")], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, 12)
                .padding(.top, 12)
            VStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.12), lineWidth: 3).frame(height: 80)
                RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.12), lineWidth: 3).frame(height: 90)
            }
            .padding(.horizontal, 34)
            .padding(.top, 34)
            .padding(.bottom, 20)
            Circle().fill(Color.butter).frame(width: 14).offset(x: 52, y: 10)
        }
    }
}

// MARK: - Sign in

struct SignInView: View {
    @Environment(AppSession.self) private var session
    @State private var mode = Mode.signUp
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var problem: String?
    @FocusState private var focus: Field?

    enum Mode: String, CaseIterable { case signUp = "Sign up", logIn = "Log in" }
    enum Field { case name, email, password }

    private var canContinue: Bool {
        email.contains("@") && password.count >= 6 && (mode == .logIn || !name.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top, spacing: 4) {
                    PipView(mood: .happy, size: 96)
                    SpeechBubble(text: mode == .signUp ? "Hi! I’m Pip. Let’s get you home." : "Welcome back! I missed you.")
                        .padding(.top, 12)
                }

                Picker("", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)

                VStack(spacing: 14) {
                    if mode == .signUp {
                        field("Your name", text: $name, systemImage: "person.fill")
                            .textContentType(.givenName)
                            .focused($focus, equals: .name)
                            .submitLabel(.next)
                            .onSubmit { focus = .email }
                    }
                    field("Email", text: $email, systemImage: "envelope.fill")
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                    HStack(spacing: 12) {
                        Image(systemName: "lock.fill").foregroundStyle(Color.inkMuted).frame(width: 20)
                        SecureField("Password (6+ characters)", text: $password)
                            .textContentType(mode == .signUp ? .newPassword : .password)
                            .focused($focus, equals: .password)
                            .submitLabel(.go)
                            .onSubmit(submit)
                    }
                    .fieldBox()
                }

                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.roseDeep)
                        .transition(.opacity)
                }

                Button(action: submit) {
                    if session.isWorking {
                        ProgressView().tint(.black)
                    } else {
                        Text(mode == .signUp ? "Create account" : "Log in")
                    }
                }
                .buttonStyle(ChunkyButtonStyle(fullWidth: true))
                .disabled(!canContinue || session.isWorking)
                .opacity(canContinue ? 1 : 0.5)

                if mode == .logIn {
                    Button("Forgot your password?") {}
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HarmonyBackground())
        .animation(.smooth, value: mode)
    }

    private func field(_ title: String, text: Binding<String>, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).foregroundStyle(Color.inkMuted).frame(width: 20)
            TextField(title, text: text)
        }
        .fieldBox()
    }

    private func submit() {
        guard canContinue, !session.isWorking else { return }
        problem = nil
        Task {
            let message = await session.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password,
                                               name: mode == .signUp ? name : nil, isNewAccount: mode == .signUp)
            withAnimation { problem = message }
        }
    }
}

// MARK: - Join or create a household

struct HouseholdChoiceView: View {
    @Environment(AppSession.self) private var session
    @State private var choice = Choice.join
    @State private var code = ""
    @State private var householdName = ""
    @State private var problem: String?

    enum Choice { case join, create }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 4) {
                    PipView(mood: .happy, size: 96)
                    SpeechBubble(text: "Nice to meet you, \(session.profile.name)! Where do you live?")
                        .padding(.top, 12)
                }

                choiceCard(.join, title: "Join a household", detail: "Someone already set it up. Enter their invite code.", symbol: "door.left.hand.open", tint: .skySoft)
                if choice == .join {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Image(systemName: "key.fill").foregroundStyle(Color.inkMuted).frame(width: 20)
                            TextField(session.usesSupabase ? "Invite code, like CAS-4821" : "Invite code, like GIR-4821", text: $code)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .onSubmit(join)
                        }
                        .fieldBox()
                        if let problem, choice == .join {
                            Label(problem, systemImage: "exclamationmark.circle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.roseDeep)
                        }
                        Button(action: join) {
                            if session.isWorking { ProgressView().tint(.black) } else { Text("Join household") }
                        }
                        .buttonStyle(ChunkyButtonStyle(fullWidth: true))
                        .disabled(code.count < 4 || session.isWorking)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                choiceCard(.create, title: "Create a household", detail: "You’re the first one here. Invite the others after.", symbol: "house.and.flag.fill", tint: .leafSoft)
                if choice == .create {
                    VStack(spacing: 8) {
                        HStack(spacing: 12) {
                            Image(systemName: "house.fill").foregroundStyle(Color.inkMuted).frame(width: 20)
                            TextField("Household name, like Casa Girasol", text: $householdName)
                                .onSubmit(create)
                        }
                        .fieldBox()
                        if let problem, choice == .create {
                            Label(problem, systemImage: "exclamationmark.circle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.roseDeep)
                        }
                        Button(action: create) {
                            if session.isWorking { ProgressView().tint(.black) } else { Text("Create household") }
                        }
                        .buttonStyle(ChunkyButtonStyle(fullWidth: true))
                        .disabled(householdName.trimmingCharacters(in: .whitespaces).isEmpty || session.isWorking)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Button("Use a different account") { session.signOut() }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(HarmonyBackground())
        .animation(.smooth, value: choice)
    }

    private func choiceCard(_ value: Choice, title: String, detail: String, symbol: String, tint: Color) -> some View {
        Button {
            choice = value
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(Color.ink)
                    .frame(width: 52, height: 52)
                    .background(tint, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).headline(.headline).foregroundStyle(Color.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Color.inkMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: choice == value ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(choice == value ? Color.brand : Color.hairline)
            }
            .card()
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(choice == value ? Color.brand : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice == value ? .isSelected : [])
    }

    private func join() {
        guard !session.isWorking else { return }
        problem = nil
        Task { problem = await session.join(code: code.trimmingCharacters(in: .whitespaces)) }
    }

    private func create() {
        let name = householdName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !session.isWorking else { return }
        problem = nil
        Task { problem = await session.createHousehold(named: name) }
    }
}

extension View {
    /// The white rounded box around text fields.
    func fieldBox() -> some View {
        padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Color.surface, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.hairline))
    }
}

#Preview("Splash") { SplashView().environment(AppSession()) }
#Preview("Sign in") { SignInView().environment(AppSession()) }
#Preview("Household") { HouseholdChoiceView().environment(AppSession()) }
