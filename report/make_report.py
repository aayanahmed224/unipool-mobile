"""UniPool lab project report (PDF) banata hai.

Chalane ka tareeqa:  python report/make_report.py
Output:              report/UniPool_Project_Report.pdf

Members ke naam neeche MEMBERS mein likhein. Naye screenshots report/screens
mein daal kar SCREENS list mein add karein, phir script dobara chalayein.
"""
import os
import re
from datetime import date

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import cm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate, Frame, Image, KeepTogether, NextPageTemplate, PageBreak,
    PageTemplate, Paragraph, Preformatted, XPreformatted, Spacer, Table, TableStyle,
)
from reportlab.platypus.tableofcontents import TableOfContents

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "UniPool_Project_Report.pdf")
SHOTS = os.path.join(HERE, "screens")

# ---------------------------------------------------------------- settings
MEMBERS = [
    # ("Name", "Registration no."),
    ("Aayan Ahmed", "FA24-BCS-063"),
    ("Abdullah Saleem", "FA24-BCS-114"),
]
COURSE = "Mobile Application Development (Lab)"
SUBMITTED_TO = "Sir Majid Ayub"          # teacher ka naam (optional)
INSTITUTE = "COMSATS University Islamabad, Wah Campus"

# (file in report/screens, caption, short description)
SCREENS = [
    ("login.jpg", "Sign in", "Email and password sign in with Firebase Authentication, plus Google sign in."),
    ("signup.jpg", "Create account", "New users pick rider or driver, give a phone number, and get a verification email."),
    ("home-rider.jpg", "Home (rider mode)", "Greeting, upcoming trip with live status, and quick search."),
    ("home-driver.jpg", "Home (driver mode)", "Driver dashboard: upcoming rides, riders and money received, Offer a ride."),
    ("offer-ride.jpg", "Offer a ride", "Driver posts pickup, drop-off, date, time, fare, seats, vehicle and preferences. Saved to Firestore 'rides'."),
    ("search.jpg", "Find a ride", "Rider searches by place, day and vehicle type. Results stream live from Firestore."),
    ("trip-card.jpg", "Trip card with arrival alert", "After the driver taps \"I'm here\" the rider sees the arrival message. Chat, call, live location, pay, report."),
    ("bookings.jpg", "Driver bookings", "Driver sees riders on each ride: chat, call, live location, I'm here, Got paid, Report."),
    ("chat.jpg", "In-ride chat", "Real-time chat stored in Firestore. Double tick shows the message was read."),
    ("receipt.jpg", "Payment receipt", "Generated after the driver confirms payment. Can be shared."),
    ("refund-slip.jpg", "Refund slip", "Generated when a paid booking is cancelled and the driver refunds."),
    ("profile.jpg", "Profile", "Name, email, rating and reviews, personal info, vehicles, settings and log out. Email and phone number blurred for privacy."),
    ("vehicle.jpg", "Add a vehicle", "Driver adds a bike or car with model, number plate and registration card photo; it waits for admin approval."),
    ("auth-providers.jpg", "Firebase Authentication: sign-in methods", "Email/Password and Google sign in are enabled in the Firebase project used by the app."),
    ("auth-users.jpg", "Firebase Authentication: registered users", "Accounts created from the app's sign up screen (email or Google). Emails are partly hidden for privacy."),
    ("firestore-users.jpg", "Cloud Firestore: users collection", "Profile document written by the app at sign up: name, email, role, vehicles, verification status."),
    ("firestore-rides.jpg", "Cloud Firestore: rides collection", "A ride posted from the Offer a ride screen: route, departure time, driver, map points, fare and seats left."),
    ("firestore-bookings.jpg", "Cloud Firestore: bookings collection", "A seat booked by a rider: driver, passenger, payment time, status, with a messages sub-collection for chat."),
]

# ---------------------------------------------------------------- fonts
FONTS = r"C:\Windows\Fonts"
pdfmetrics.registerFont(TTFont("Body", os.path.join(FONTS, "segoeui.ttf")))
pdfmetrics.registerFont(TTFont("Body-Bold", os.path.join(FONTS, "segoeuib.ttf")))
pdfmetrics.registerFont(TTFont("Body-Italic", os.path.join(FONTS, "segoeuii.ttf")))
pdfmetrics.registerFont(TTFont("Mono", os.path.join(FONTS, "consola.ttf")))
pdfmetrics.registerFont(TTFont("Mono-Bold", os.path.join(FONTS, "consolab.ttf")))
pdfmetrics.registerFontFamily("Body", normal="Body", bold="Body-Bold", italic="Body-Italic", boldItalic="Body-Bold")
pdfmetrics.registerFont(TTFont("Sym", os.path.join(FONTS, "seguisym.ttf")))
SYM_CHARS = set(TTFont("tmp2", os.path.join(FONTS, "seguisym.ttf")).face.charToGlyph)
MONO_CHARS = set(TTFont("tmp", os.path.join(FONTS, "consola.ttf")).face.charToGlyph)

GREEN = colors.HexColor("#14532D")
LEAF = colors.HexColor("#1E8A4C")
AMBER = colors.HexColor("#F2A527")
INK = colors.HexColor("#1B1F1D")
SLATE = colors.HexColor("#5B6660")
PALE = colors.HexColor("#EEF5F0")
LINE = colors.HexColor("#D5DED8")

S = {
    "body": ParagraphStyle("body", fontName="Body", fontSize=10.5, leading=15.5, textColor=INK, spaceAfter=7),
    "small": ParagraphStyle("small", fontName="Body", fontSize=9, leading=12.5, textColor=SLATE),
    "h1": ParagraphStyle("h1", fontName="Body-Bold", fontSize=20, leading=25, textColor=GREEN, spaceBefore=4, spaceAfter=12),
    "h2": ParagraphStyle("h2", fontName="Body-Bold", fontSize=13.5, leading=18, textColor=GREEN, spaceBefore=12, spaceAfter=6),
    "bullet": ParagraphStyle("bullet", fontName="Body", fontSize=10.5, leading=15, textColor=INK, leftIndent=14, bulletIndent=3, spaceAfter=3),
    "cap": ParagraphStyle("cap", fontName="Body-Bold", fontSize=10, leading=13, textColor=INK, alignment=TA_CENTER),
    "capd": ParagraphStyle("capd", fontName="Body", fontSize=8.5, leading=11.5, textColor=SLATE, alignment=TA_CENTER),
    "file": ParagraphStyle("file", fontName="Mono-Bold", fontSize=10, leading=13, textColor=colors.white),
    "code": ParagraphStyle("code", fontName="Mono", fontSize=6.9, leading=8.6, textColor=INK),
    "snip": ParagraphStyle("snip", fontName="Mono", fontSize=8, leading=10.2, textColor=INK),
    "toc1": ParagraphStyle("toc1", fontName="Body-Bold", fontSize=11, leading=17, leftIndent=0),
    "toc2": ParagraphStyle("toc2", fontName="Body", fontSize=9.5, leading=13, leftIndent=16, textColor=SLATE),
}


def P(text, style="body"):
    return Paragraph(text, S[style])


def bullets(items):
    return [Paragraph(t, S["bullet"], bulletText="•") for t in items]


def table(rows, widths, head=True, font=9.5):
    t = Table(rows, colWidths=widths, repeatRows=1 if head else 0)
    st = [
        ("FONT", (0, 0), (-1, -1), "Body", font),
        ("TEXTCOLOR", (0, 0), (-1, -1), INK),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("GRID", (0, 0), (-1, -1), 0.5, LINE),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]
    if head:
        st += [("BACKGROUND", (0, 0), (-1, 0), GREEN), ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
               ("FONT", (0, 0), (-1, 0), "Body-Bold", font)]
        st += [("BACKGROUND", (0, i), (-1, i), PALE) for i in range(2, len(rows), 2)]
    t.setStyle(TableStyle(st))
    return t


def cell(text, style="small"):
    return Paragraph(text, S[style])


def clean(line):
    """Font mein na hone wale characters (emoji waghera) ko '?' bana do."""
    return "".join(c if (ord(c) in MONO_CHARS or ord(c) in SYM_CHARS) else "?"
                   for c in line.replace("\t", "  ").replace("\U0001F553", "◷"))


def markup(text):
    """XPreformatted ke liye: HTML escape, aur ✓ ★ jaise nishan Symbol font mein."""
    out = []
    for c in text:
        if c == "&":
            out.append("&amp;")
        elif c == "<":
            out.append("&lt;")
        elif c == ">":
            out.append("&gt;")
        elif c != "\n" and ord(c) not in MONO_CHARS:
            out.append(f'<font name="Sym">{c}</font>')
        else:
            out.append(c)
    return "".join(out)


def snippet(path, start, end):
    lines = open(os.path.join(ROOT, path), encoding="utf-8").read().splitlines()[start - 1:end]
    body = "\n".join(clean(l) for l in lines)
    t = Table([[cell(f"{path}  (lines {start}-{end})", "file")], [XPreformatted(markup(body), S["snip"])]],
              colWidths=[17 * cm])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), GREEN), ("BACKGROUND", (0, 1), (-1, -1), colors.HexColor("#F6F8F7")),
        ("BOX", (0, 0), (-1, -1), 0.5, LINE), ("LEFTPADDING", (0, 0), (-1, -1), 7),
    ]))
    return t


# ---------------------------------------------------------------- document
class Doc(BaseDocTemplate):
    def __init__(self, path):
        super().__init__(path, pagesize=A4, leftMargin=2 * cm, rightMargin=2 * cm, topMargin=2 * cm,
                         bottomMargin=1.8 * cm, title="UniPool - Mobile Application Development Lab Project",
                         author=", ".join(n for n, _ in MEMBERS if n) or "UniPool team")
        frame = Frame(self.leftMargin, self.bottomMargin, self.width, self.height, id="f")
        self.addPageTemplates([PageTemplate("cover", [frame], onPage=self.cover_bg),
                               PageTemplate("page", [frame], onPage=self.decor)])

    def cover_bg(self, c, d):
        w, h = A4
        c.setFillColor(GREEN)
        c.rect(0, h - 9.5 * cm, w, 9.5 * cm, stroke=0, fill=1)
        c.setFillColor(AMBER)
        c.rect(0, h - 9.7 * cm, w, 0.2 * cm, stroke=0, fill=1)

    def decor(self, c, d):
        w, h = A4
        c.setStrokeColor(LINE)
        c.line(2 * cm, h - 1.4 * cm, w - 2 * cm, h - 1.4 * cm)
        c.setFont("Body", 8.5)
        c.setFillColor(SLATE)
        c.drawString(2 * cm, h - 1.2 * cm, "UniPool - University Carpooling App")
        c.drawRightString(w - 2 * cm, h - 1.2 * cm, COURSE)
        c.drawCentredString(w / 2, 1.1 * cm, f"Page {d.page}")

    def afterFlowable(self, f):
        if isinstance(f, Paragraph) and f.style.name in ("h1", "h2"):
            level = 0 if f.style.name == "h1" else 1
            text = re.sub("<[^>]+>", "", f.getPlainText())
            key = f"h{id(f)}"
            self.canv.bookmarkPage(key)
            self.canv.addOutlineEntry(text, key, level=level, closed=level == 0)
            if getattr(f, "_toc", True):
                self.notify("TOCEntry", (level, text, self.page, key))


def H1(t):
    return P(t, "h1")


def H2(t):
    return P(t, "h2")


story = []

# ---- cover
logo = os.path.join(ROOT, "assets", "logo.png")
if not os.path.exists(logo):
    logo = os.path.join(ROOT, "..", "unipool-website", "assets", "logo.png")
story += [Spacer(1, 1.2 * cm)]
cover_title = ParagraphStyle("ct", fontName="Body-Bold", fontSize=40, leading=46, textColor=colors.white)
cover_sub = ParagraphStyle("cs", fontName="Body", fontSize=14, leading=20, textColor=colors.HexColor("#D9EBDF"))
head = [[Image(logo, 2.6 * cm, 2.6 * cm) if os.path.exists(logo) else "",
         [Paragraph("UniPool", cover_title),
          Paragraph("A carpooling mobile app for university students", cover_sub)]]]
ht = Table(head, colWidths=[3.3 * cm, 13.7 * cm])
ht.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE")]))
story += [ht, Spacer(1, 3.6 * cm)]
cover_h = P("Lab Project Report", "h1")
cover_h._toc = False
story += [cover_h,
          P(f"<b>Course:</b> {COURSE}"),
          P(f"<b>Institute:</b> {INSTITUTE}")]
if SUBMITTED_TO:
    story += [P(f"<b>Submitted to:</b> {SUBMITTED_TO}")]
story += [P("<b>Platform:</b> Flutter (Dart), Android"),
          P("<b>Database / back end:</b> <font color='#1E8A4C'><b>Firebase</b></font> "
            "(Firebase Authentication + Cloud Firestore + Firebase Cloud Messaging)"),
          Spacer(1, 0.5 * cm), P("Group members", "h2")]
story[-1]._toc = False
mrows = [["#", "Name", "Registration no."]]
for i, (n, r) in enumerate(MEMBERS, 1):
    mrows.append([str(i), n or " ", r or " "])
mt = table(mrows, [1.2 * cm, 9 * cm, 6.8 * cm], font=11)
mt.setStyle(TableStyle([("TOPPADDING", (0, 1), (-1, -1), 8), ("BOTTOMPADDING", (0, 1), (-1, -1), 8)]))
story += [mt, Spacer(1, 0.6 * cm), P(f"Date: {date.today():%d %B %Y}", "small"),
          NextPageTemplate("page"), PageBreak()]

# ---- contents
toc = TableOfContents()
toc.levelStyles = [S["toc1"], S["toc2"]]
t = H1("Contents")
t._toc = False
story += [t, toc, PageBreak()]

# ---- 1 introduction
story += [H1("1. Introduction"),
          P("<b>UniPool</b> is an Android app, built with Flutter, that lets university students share rides "
            "to and from campus. A student who drives (bike or car) posts a ride with route, time, fare and "
            "empty seats. Other students search, book a seat, chat with the driver, follow the driver's live "
            "location and pay the fare. Everything is stored in <b>Firebase</b>, so all phones see changes in "
            "real time."),
          H2("1.1 Problem"),
          P("Students travelling from the same area to campus usually go alone, pay full fare for transport, "
            "and have no safe way to find classmates going the same way. Ride hailing apps are costly for "
            "daily use and are not limited to verified students."),
          H2("1.2 Objectives"),
          *bullets([
              "Let drivers offer empty seats and let riders find and book them in a few taps.",
              "Keep the community safe: email verification, student ID verification, verified vehicles, "
              "ratings, reports and women-only rides.",
              "Make the trip easy: in-app chat with read ticks, call button, live location, "
              "\"driver has arrived\" alert and reminders before the ride.",
              "Record payments clearly with receipts and refund slips.",
              "Use a real cloud back end (Firebase) with secure rules, not dummy data.",
          ]),
          H2("1.3 Users of the app"),
          table([["Role", "What they can do"],
                 [cell("<b>Rider</b>"), cell("Search rides, book a seat, chat and call the driver, see live location, pay, "
                                             "get a receipt, rate the driver, report a problem.")],
                 [cell("<b>Driver</b>"), cell("Add a vehicle, post rides (one day or repeating), manage bookings, tap "
                                              "\"I'm here\", confirm payment, refund, rate riders.")],
                 [cell("<b>Admin</b>"), cell("Approves student IDs and vehicles and handles reports (through a small "
                                             "admin panel that reads the same Firestore database).")]],
                [3 * cm, 14 * cm]),
          PageBreak()]

# ---- 2 tools
story += [H1("2. Tools and Technologies"),
          table([["Part", "Technology"],
                 [cell("Front end"), cell("Flutter 3 with Dart, Material 3 design, Google Fonts (Barlow), light and dark theme")],
                 [cell("Database"), cell("<b>Firebase Cloud Firestore</b> (NoSQL, real-time snapshots, transactions)")],
                 [cell("Authentication"), cell("<b>Firebase Authentication</b>: email and password, email verification, "
                                               "password reset, Google sign in")],
                 [cell("Notifications"), cell("Firebase Cloud Messaging (push) sent by a small Cloudflare Worker; "
                                              "flutter_local_notifications for exact ride reminders")],
                 [cell("Maps and location"), cell("flutter_map with OpenStreetMap tiles, latlong2, geolocator for live location")],
                 [cell("Security"), cell("Firestore Security Rules (firestore.rules), per-user private sub-collections")],
                 [cell("Other packages"), cell("image_picker, shared_preferences, workmanager, url_launcher, share_plus, http, timezone")],
                 [cell("IDE / testing"), cell("Android Studio / VS Code, Flutter SDK, tested on a real Google Pixel 8 phone")]],
                [4 * cm, 13 * cm]),
          H2("2.1 Database used"),
          P("The project uses <b>Firebase</b> (not Supabase). Firebase project id: <b>unipool-f3fa8</b>. "
            "The app connects with <font name='Mono'>Firebase.initializeApp()</font> in <font name='Mono'>main.dart</font> "
            "and then uses the <font name='Mono'>firebase_auth</font>, <font name='Mono'>cloud_firestore</font> and "
            "<font name='Mono'>firebase_messaging</font> packages."),
          H2("2.2 Project structure"),
          table([["Folder", "Contents"],
                 [cell("lib/main.dart"), cell("App start: Firebase setup, theme, routes")],
                 [cell("lib/screens/"), cell("All screens: auth, onboarding, home, search, ride details, trips, bookings, profile, vehicles, account")],
                 [cell("lib/widgets/"), cell("Reusable widgets: ride ticket, booking card, offer ride sheet, maps, avatars")],
                 [cell("lib/services/"), cell("Back-end code: auth, rides, bookings, chat, reviews, live location, push, reminders")],
                 [cell("lib/user_data.dart"), cell("Data models: AppUser, RidePool, Booking, Review, ChatMessage")],
                 [cell("firestore.rules"), cell("Security rules for every collection")]],
                [4 * cm, 13 * cm]),
          PageBreak()]

# ---- 3 features
story += [H1("3. Main Features"),
          H2("3.1 Authentication"),
          *bullets(["Sign up with name, email, password, phone and role (rider or driver).",
                    "Verification email is sent; unverified accounts are asked to verify.",
                    "Sign in with email and password or with Google.",
                    "Forgot password sends a reset link from Firebase.",
                    "Profile is saved in Firestore <font name='Mono'>users/{uid}</font>; the phone number is kept private."]),
          H2("3.2 Rides"),
          *bullets(["Driver posts a ride: pickup and drop-off on the map, date, time, fare per seat, seats, vehicle.",
                    "Repeat options: only this day, next 5 weekdays, or every day for 7 days.",
                    "Preferences: women only, AC, no smoking, luggage, quiet ride.",
                    "Rider searches by place, day and vehicle type; results update live.",
                    "Booking uses a Firestore <b>transaction</b>, so two riders can never take the last seat at the same time."]),
          H2("3.3 During the trip"),
          *bullets(["Chat between rider and driver, with single tick (sent) and double tick (read).",
                    "Call button, live location sharing on the map.",
                    "Driver taps <b>I'm here</b>, and the rider gets a \"driver has arrived\" notification.",
                    "Exact reminder notification before the ride time (for the driver only when someone has booked)."]),
          H2("3.4 Payments, reviews and safety"),
          *bullets(["Pay by cash or wallet; driver confirms with <b>Got paid</b> and a receipt is created.",
                    "Cancelled paid bookings get a refund slip.",
                    "Riders and drivers rate each other with stars and comments.",
                    "Report a user; student ID and vehicle verification; suspended accounts can send a review request."]),
          PageBreak()]

# ---- 4 database
story += [H1("4. Database Design (Cloud Firestore)"),
          P("Firestore stores data as collections of documents. The app uses these collections:"),
          table([["Collection", "Stores", "Main fields"],
                 [cell("users/{uid}"), cell("Profile of every user"), cell("name, email, isDriver, bike, car, photo, university, gender, isVerified, status")],
                 [cell("users/{uid}/private"), cell("Private data (owner only)"), cell("phone, payout account, FCM token")],
                 [cell("rides/{rideId}"), cell("Rides posted by drivers"), cell("driverId, from, to, time, fare, seats, seatsTaken, vehicle, prefs, status")],
                 [cell("rides/{id}/private"), cell("Driver contact (booked riders only)"), cell("phone, payout")],
                 [cell("bookings/{rideId_uid}"), cell("A rider's seat on a ride"), cell("rideId, driverId, passengerId, status, payMethod, payStatus, arrivedAt")],
                 [cell("bookings/{id}/messages"), cell("Chat messages"), cell("from, text, at, read")],
                 [cell("bookings/{id}/live"), cell("Live location"), cell("lat, lng, at")],
                 [cell("reviews/{id}"), cell("Star ratings"), cell("from, to, stars, comment, createdAt")],
                 [cell("vehicles/{uid_type}"), cell("Vehicles for admin approval"), cell("type, model, plate, status")],
                 [cell("verifications/{uid}"), cell("Student ID verification"), cell("card image, status")],
                 [cell("reports, appeals, phones, config, admins"), cell("Safety and settings"), cell("reports, review requests, unique phone numbers, app settings")]],
                [4.3 * cm, 4.7 * cm, 8 * cm]),
          H2("4.1 Security rules"),
          P("All access is checked by <font name='Mono'>firestore.rules</font>. For example, a user can edit only "
            "their own profile, only the driver can change their ride, only the two people in a booking can read "
            "its chat, and a ride can only use a vehicle that the admin has approved."),
          snippet("firestore.rules", 64, 70),
          PageBreak()]

# ---- 5 database operations
story += [H1("5. Back-end Connectivity and Database Operations"),
          P("The screens never talk to Firebase directly; they call service classes in <font name='Mono'>lib/services</font>. "
            "Below are the main operations (Create, Read, Update, Delete) with the actual code."),
          KeepTogether([H2("5.1 Sign up (Firebase Auth + Firestore create)"), snippet("lib/services/auth_service.dart", 67, 105)]),
          KeepTogether([H2("5.2 Sign in"), snippet("lib/services/auth_service.dart", 107, 122)]),
          KeepTogether([H2("5.3 Post a ride (create) and read rides live (read)"), snippet("lib/services/ride_service.dart", 23, 43)]),
          KeepTogether([H2("5.4 Book a seat (transaction / update)"), snippet("lib/services/ride_service.dart", 110, 135)]),
          KeepTogether([H2("5.5 Send a chat message"), snippet("lib/services/social_service.dart", 63, 76)]),
          table([["Operation", "Where in the app", "Firestore call"],
                 [cell("Create"), cell("Sign up, post ride, book seat, send message, review"), cell("set(), add(), transaction.set()")],
                 [cell("Read"), cell("Home, search, bookings, chat, profile"), cell("snapshots() streams, get()")],
                 [cell("Update"), cell("Edit ride, mark paid, I'm here, read ticks, profile edit"), cell("update(), transaction.update()")],
                 [cell("Delete / cancel"), cell("Cancel booking or ride, remove vehicle, stop live location"), cell("delete(), status = cancelled")]],
                [3 * cm, 8 * cm, 6 * cm]),
          PageBreak()]

# ---- 6 screenshots
story += [H1("6. Application Screenshots"),
          P("Screenshots are taken from the app running on a real Android phone (Google Pixel 8) "
            "connected to the live Firebase project.")]
cells, missing, wide = [], [], []
for i, (f, cap, desc) in enumerate(SCREENS):
    path = os.path.join(SHOTS, f)
    if not os.path.exists(path):
        missing.append(f)
        continue
    from PIL import Image as PILImage
    w, h = PILImage.open(path).size
    if w > h:  # wide (console) screenshot: full width
        wide.append(KeepTogether([Spacer(1, 6), Image(path, 16 * cm, 16 * cm * h / w), Spacer(1, 4),
                                  P(f"Figure: {cap}", "cap"), P(desc, "capd"), Spacer(1, 12)]))
        continue
    ih = 9.6 * cm
    cells.append([Image(path, ih * w / h, ih), Spacer(1, 4), P(cap, "cap"), P(desc, "capd")])
rows = [cells[i:i + 2] for i in range(0, len(cells), 2)]
if rows and len(rows[-1]) == 1:
    rows[-1].append("")
if rows:
    st = Table(rows, colWidths=[8.5 * cm, 8.5 * cm])
    st.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("ALIGN", (0, 0), (-1, -1), "CENTER"),
                            ("BOTTOMPADDING", (0, 0), (-1, -1), 16)]))
    story.insert(len(story), st)
if wide:
    story += [PageBreak(), H2("6.1 Authentication and database in Firebase"),
              P("These screenshots are from the Firebase console of the same project (unipool-f3fa8). They show the "
                "accounts created through the app's authentication screens and the documents the app writes to Cloud "
                "Firestore when users sign up, post rides and book seats."), *wide]
if missing:
    print("Screenshots not found yet (skipped):", ", ".join(missing))
story += [PageBreak()]

# ---- 7 testing + conclusion
story += [H1("7. Testing"),
          P("The app was tested on a real phone with two accounts (one rider, one driver) against the live Firebase project."),
          table([["Test", "Steps", "Result"],
                 [cell("Sign up / sign in"), cell("Create account, verify email, sign out, sign in again"), cell("Pass")],
                 [cell("Post a ride"), cell("Driver adds vehicle (admin approves), posts ride"), cell("Pass, appears in rider search")],
                 [cell("Book a seat"), cell("Rider books; seats left drops by one"), cell("Pass")],
                 [cell("Chat + read ticks"), cell("Send message, open on other phone"), cell("Pass, tick turns double")],
                 [cell("Driver arrived"), cell("Driver taps I'm here"), cell("Pass, rider gets notification")],
                 [cell("Reminder"), cell("Book a ride, wait for reminder time"), cell("Pass, exact time")],
                 [cell("Payment"), cell("Rider pays, driver taps Got paid"), cell("Pass, receipt created")],
                 [cell("Vehicle approval"), cell("Driver adds a vehicle, admin approves it, driver can then post a ride with it"), cell("Pass")]],
                [4 * cm, 8.5 * cm, 4.5 * cm]),
          H1("8. Conclusion"),
          P("UniPool is a complete Flutter app with a working front end and a real Firebase back end. "
            "Users sign up and sign in with Firebase Authentication, and all rides, bookings, chats, payments "
            "and reviews are saved and synced in Cloud Firestore in real time. Security rules protect private "
            "data. In future the app can add in-app online payments and route matching on the way."),
          PageBreak()]

# ---- 9 source code
story += [H1("9. Complete Source Code"),
          P("All Dart files from the <font name='Mono'>lib</font> folder, followed by "
            "<font name='Mono'>pubspec.yaml</font> and <font name='Mono'>firestore.rules</font>.")]
files = []
for d, _, fs in os.walk(os.path.join(ROOT, "lib")):
    files += [os.path.join(d, f) for f in fs if f.endswith(".dart")]
order = lambda p: (0 if p.endswith("main.dart") else 1, os.path.relpath(p, ROOT).replace("\\", "/"))
files = sorted(files, key=order) + [os.path.join(ROOT, "pubspec.yaml"), os.path.join(ROOT, "firestore.rules")]
WRAP = 128
total = 0
for path in files:
    rel = os.path.relpath(path, ROOT).replace("\\", "/")
    src = open(path, encoding="utf-8").read().splitlines()
    if rel == "pubspec.yaml":  # sirf kaam ki lines, Flutter ke default comments nahi
        src = [l for l in src if not l.lstrip().startswith("#") and l.strip()]
    total += len(src)
    bar = Table([[cell(rel, "file"), cell(f"{len(src)} lines", "file")]], colWidths=[14 * cm, 3 * cm])
    bar.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), GREEN), ("ALIGN", (1, 0), (1, 0), "RIGHT")]))
    h = H2(rel)
    h._toc = True
    story += [KeepTogether([h, bar])]
    out = []
    for n, line in enumerate(src, 1):
        line = clean(line)
        first = True
        while True:
            part, line = line[:WRAP], line[WRAP:]
            out.append(f"{n:4d}  {part}" if first else f"      {part}")
            first = False
            if not line:
                break
    for i in range(0, len(out), 90):
        story.append(XPreformatted(markup("\n".join(out[i:i + 90])), S["code"]))
    story.append(Spacer(1, 10))

doc = Doc(OUT)
doc.multiBuild(story)
print(f"Saved {OUT}  ({len(files)} files, {total} lines of code)")
