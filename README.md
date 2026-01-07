# 📚 Classistant

**Your Academic Companion** - A modern classroom management app for students and class representatives.

![Flutter](https://img.shields.io/badge/Flutter-3.38+-02569B?logo=flutter)
![Supabase](https://img.shields.io/badge/Supabase-Backend-3ECF8E?logo=supabase)
![License](https://img.shields.io/badge/License-MIT-blue)

## ✨ Features

### For Students
- 📅 **Today View** - See today's classes at a glance
- ✅ **Quick Attendance** - Mark present/absent with one tap
- 📊 **Attendance Analytics** - Track your attendance percentage per subject
- 📝 **Assignments** - Personal assignment tracker with due dates
- 📁 **Resources** - Access shared notes, PDFs, and study materials
- 📢 **Announcements** - Stay updated with class announcements

### For Class Representatives (CRs)
- 🗓️ **Timetable Management** - Create and edit class schedules
- 📣 **Post Announcements** - Share updates with image attachments
- 📌 **Pin Important Content** - Highlight critical resources and announcements
- 👥 **Member Management** - View classroom members

### For Admins
- 🏫 **Create Classrooms** - Set up classrooms with unique codes
- 👑 **Role Management** - Promote students to CR (max 2 per classroom)
- 🔗 **Share Invites** - Easy sharing with pre-filled classroom details

## 🛠️ Tech Stack

- **Frontend**: Flutter (Dart)
- **Backend**: Supabase (PostgreSQL, Auth, Storage)
- **Authentication**: Google Sign-In
- **Design**: Windows 11 Fluent Design inspired

## 📱 Screenshots

*Coming soon*

## 🚀 Getting Started

### Prerequisites
- Flutter 3.38 or higher
- Android Studio / VS Code
- Supabase account

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/Rameezuddinmohammed/Classistant.git
   cd Classistant/classistant_app
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure Supabase**
   
   Create a Supabase project and update `lib/main.dart` with your credentials:
   ```dart
   await Supabase.initialize(
     url: 'YOUR_SUPABASE_URL',
     anonKey: 'YOUR_ANON_KEY',
   );
   ```

4. **Configure Google Sign-In**
   
   - Create a project in Google Cloud Console
   - Enable Google Sign-In API
   - Add your SHA-1 fingerprint
   - Update the Web Client ID in `lib/features/auth/presentation/screens/login_screen.dart`

5. **Run the app**
   ```bash
   flutter run
   ```

## 📂 Project Structure

```
classistant_app/
├── lib/
│   ├── core/
│   │   ├── router/         # App navigation
│   │   └── theme/          # Colors and theming
│   ├── features/
│   │   ├── announcements/  # Announcements with reactions
│   │   ├── assignments/    # Personal assignment tracker
│   │   ├── attendance/     # Attendance marking & analytics
│   │   ├── auth/           # Login & profile setup
│   │   ├── classroom/      # Create/join classrooms
│   │   ├── home/           # Today view & navigation
│   │   ├── members/        # Member list & role management
│   │   ├── profile/        # User profile & settings
│   │   ├── resources/      # File sharing
│   │   ├── splash/         # Splash screen
│   │   └── timetable/      # Schedule management
│   └── main.dart
├── docs/
│   ├── USER_FLOWS.md       # Detailed user flows
│   └── DESIGN_SYSTEM.md    # Design guidelines
└── pubspec.yaml
```

## 👥 Roles & Permissions

| Permission | Admin | CR | Student |
|------------|-------|-----|---------|
| Delete classroom | ✅ | ❌ | ❌ |
| Manage roles | ✅ | ❌ | ❌ |
| Edit timetable | ✅ | ❌ | ❌ |
| Post announcements | ✅ | ✅ | ❌ |
| Pin resources | ✅ | ✅ | ❌ |
| Upload resources | ✅ | ✅ | ✅ |
| Mark attendance | ✅ | ✅ | ✅ |

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Built with [Flutter](https://flutter.dev/)
- Backend powered by [Supabase](https://supabase.com/)
- Icons from [Material Design](https://material.io/icons/)

---

Made with ❤️ for students everywhere
