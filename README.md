# AMS Stop Complaining

iPhone app after Will Bowen's book *A Complaint Free World*: 21 days in a row without complaining out loud.
A band switches wrists at every complaint and the count starts again; caught-in-time moments count as wins.

- Today: ring "Day N of 21", the band's wrist, longest run, free days, caught today; "I complained", "Caught it in time"; evening check.
- Turn it around: kind (complaint, gossip, criticism, sarcasm), say it again better ("I get to …"), a photo.
- Evening check: what went well + up to 4 photos; optional line into PARAGON (`amspara://capture`).
- History: month, year, photos; stages from the book.
- Lock Screen / Control Center / Action Button buttons, a "Day of 21" widget, Siri phrases.
- Links in: `amsstop://today|complained|caught|evening|history`. Figure for Walk Through's Board: `Documents/Glance/complaints.json` in Walk Through's iCloud container.

Build: `xcodegen generate`, then open `AMSStopComplaining.xcodeproj`. Rules: `swift test --package-path Core`.
Spec: `Docs/SPEC.md`. 🚨 Invented data only in this repository.
