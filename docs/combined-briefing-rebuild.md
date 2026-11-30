# COSS Brief Pro — combined briefing rebuild (approved review, 30 Nov 2026)

STATUS: Requirements approved; implementation and APK validation pending. Do not treat this document as a live safe system of work.

## Global
- Every option is tick-to-choose, never tick-to-delete. Unselected by default; selected options visually highlighted. Multiple choice where applicable, exclusive choice for incompatible arrangements.
- Persist saved COSS name and PTS number (3-second hold to edit). Optional photo. Briefing-specific editable Block Item Number directly below profile, cleared on new briefing but preserved in saved briefing.
- No repeated questions across sections. Generate written, short and spoken briefs only from verified entered facts. Do not fabricate authority or isolation.
- Save/reopen, PDF/email, training example clearly marked NOT FOR OPERATIONAL USE. Three optional questions derived only from entered briefing information.
- Keep current monitoring/clearance/handback functions; do not silently remove them.

## 1 Personnel
COSS from profile. ES name/contact, PICOP name/contact, Other.

## 2 Work Location
ELR; blocked lines: total block safeguarded OR unlimited individually entered lines. Open lines: none / all other lines open / individually entered lines, with contradictions flagged. Start/finish M/Y/CH; yards divided by 22 to 1 decimal chain, 80 chains per mile, original yards retained. Access and Egress side by side. Work activities multi-select: Track inspection; S&C inspection; Rail grinding; Rail changing; Rail defect inspection; Ultrasonic testing; Track maintenance; S&C maintenance; Track patrolling; Vegetation clearance; Surveying; Other.

## 3 Safe System
Possession: safeguarded / separated / single line. Line blockage: with or without additional protection, Line Block Authority Number, details. Never default to authority granted.

## 4 Protection Arrangements
Protection Limits heading, immediately beneath it highlighted yellow 'ES MARKER BOARDS' with no redundant Protection Limits entry box. Reference, adjacent lines, Other; carry forward confirmed information rather than duplicate it.

## 5 Route to Site
Walking route: designated route / up cess / down cess / within blocked lines / Other. Crossing: none / designated / other authorised arrangement. Route details.

## 6 Site Hazards
Multi-select: Moving trains; Moving engineering trains; On-track plant (OTP); Uneven ballast; Slips trips and falls; Limited clearance; Noise; Poor visibility; Moving points; Manual handling; Wet or icy conditions; Steep embankments; Bridges and tunnels; Vegetation; Trailing cables and equipment; Dust and flying particles; Other. Detail/control for selected hazard.

## 7 Electrification
Non-electrified area; 25,000 V OLE; Nine-foot rule; DC third rail; 'Permits are on my person'; Other. Confirm applicability against current authorised arrangements. Never infer isolation.

## 8 Plant
Two-column quick selections: RRV; On-track machine; MEWP (Mobile Elevating Work Platform); Excavator; Rail grinder; Rail saw; Impact wrench; Generator; Lighting tower; Hand tools; Other. Shared additional detail box.

## 9 PPE
Only: All PPE required; Air-fed mask; Anti-vibration gloves; Other.

## 10 Environment
Dry/clear; Rain; Snow/ice; Strong winds; Fog; Poor lighting; Extreme heat; Flooding; Other. Shared detail box.

## 11 Emergency
Emergency contact, emergency access point, meeting point, evacuation route prompt 'In the event of an emergency, I would like you to evacuate via:' followed by line/cess/direction and safe destination. 'Nearest A&E Hospital (or call 999 in an emergency)'. Do not duplicate first aider here.

## 12 First Aid and Welfare
Name of first aider; first aid kit location; welfare facilities; Other. Hospital belongs only in 11.

## 13 Communications
Retain and review existing section for duplication.

## 14 Briefing Closing
Spoken ending exactly: 'That completes the briefing. Have you got any questions?' Optional Questions/Comments and three optional briefing-specific questions with supported answers. Do not claim team understanding without confirmation.

## 15 Permission / Off Site
Final two explicit buttons: 'Permission to Start Work' captures local date/time only after COSS confirms actual authority; 'Time Off Site' captures local date/time once site is clear. Save timestamps and elapsed time; no auto-grant of permission. Keep other operational handback requirements intact.

## Release gate
Verify state migration of existing saved briefings; inspect UI on phone/foldable; run Flutter analysis/tests and Android APK CI; confirm permissions and rules against current approved railway standards before operational use.
