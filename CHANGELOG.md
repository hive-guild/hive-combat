# Changelog

## 1.13.1

- Lower CPU and memory use in and out of combat: queued trinkets in the bank no longer rescan your bags every half second, unrelated cooldowns skip unnecessary tile and trinket redraws, **Out of Melee** runs without spawning timers, and **Layout → Share** reads and applies setups faster.
- Entering combat while unlocked or in **Preview** no longer triggers a blocked-action error, and the **Undermine Reals** reminder now waits until combat ends before resizing or shifting docked frames.
- **Loot** now sits cleanly above bars, loads icons and item quality for unlinked drops, keeps your sample visible while unlocked, and keeps third-party loot feeds hidden during combat loot too.
- Compact **Consumables** timers (`45s`, `2:05`, `12m`, `2h`) and long **Raid Debuffs** (`45`, `3m`, `1h`) now fit cleanly inside their icons in combat.
- **Consumables** and **Undermine Reals** now keep per-character lists separate across WoW Forever sub-realms and carry existing lists over automatically.
- **Ability Card** in **Row** layout now renders stacks, side-slot timers and duration bars cleanly.
- Paladin: **Vengeance** no longer shows twice when owned by **Ability Card**, and **Windfury Totem** hits during multi-target **Consecration** now show a card reliably.
- Rogue: **Deadly Poison** stays detected alongside **Windfury Totem** on your main hand so **Death Mark** cards do not fire off poison ticks.
- Frost Mage: **Cold Snap** now clears the cooldown display for **Cone of Cold** and **Ice Barrier** right away.
- Demonology Warlock: **NO PET** stays quiet while you are dead in combat too.
- Restoration Druid: **Wild Growth** tracks its 6-second cooldown, and healer and tank previews in settings show each spec cleanly when browsing from another class.
- **Everything OK?** no longer keeps showing **Reload Now** after a reload due to colour rounding, keeps your original combat-log colour backup intact, and flags unsupported client languages for combat-log numbers instead of showing green.
- Class buff warnings (**NO AURA**, **NO SHADOWFORM**, **NO BATTLE SHOUT** and friends) now retry cleanly after a loading screen instead of staying off until `/reload`.

---

- Weniger CPU-Last und Speicherverbrauch im Kampf und außerhalb: Trinkets auf der Prioritätsliste, die auf der Bank liegen, durchsuchen nicht mehr jede halbe Sekunde deine Taschen, fremde Abklingzeiten sparen überflüssige Kachel- und Trinket-Updates, **Out of Melee** kommt ohne laufende Timer aus, und **Layout → Teilen** liest und übernimmt Setups schneller.
- Ein Kampfbeginn im Entsperren-Modus oder in der **Vorschau** löst keine geblockte Blizzard-Aktion mehr aus, und **Undermine Reals** wartet jetzt bis zum Kampfende, bevor Rahmengröße oder angedockte Felder angepasst werden.
- **Beute** liegt jetzt sauber über Leisten, lädt Symbole und Qualität auch bei unverlinkten Drops, hält dein Beispiel beim Entsperren sichtbar und blendet fremde Beute-Feeds auch bei Kampfbeute aus.
- Kompakte Timer der **Verbrauchsgüter** (`45s`, `2:05`, `12m`, `2h`) und lange **Raid-Debuffs** (`45`, `3m`, `1h`) passen im Kampf jetzt sauber in ihre Symbole.
- **Verbrauchsgüter** und **Undermine Reals** trennen Charakterlisten jetzt sauber zwischen WoW-Forever-Subrealms und übernehmen bestehende Listen automatisch.
- Die **Eigene Kachel** im **Zeilen**-Layout zeigt Stacks, seitliche Timer und Laufzeitbalken jetzt ohne Überlappung.
- Paladin: **Rache** erscheint nicht mehr doppelt neben der **Eigenen Kachel**, und **Windfury-Totem**-Treffer während mehrzieliger **Weihe** bekommen wieder zuverlässig eine Karte.
- Schurke: **Tödliches Gift** bleibt auch neben **Windfury Totem** auf der Haupthand erkannt, damit **Death Mark** nicht fälschlich auf Giftticks auslöst.
- Frostmagier: **Kälteeinbruch** setzt die Abklingzeitanzeige für **Kältekegel** und **Eisbarriere** sofort zurück.
- Dämonologie-Hexenmeister: **NO PET** bleibt jetzt auch still, solange du im Kampf tot bist.
- Wiederherstellungs-Druide: **Wildwuchs** rechnet jetzt mit 6 Sekunden Abklingzeit, und Heiler- sowie Tank-Vorschauen im Menü zeigen jede Spezialisierung auch von einer anderen Klasse aus sauber an.
- **Läuft alles?** zeigt nach einem `/reload` wegen Farbrundung kein dauerhaftes **Jetzt neu laden** mehr, lässt deine ursprüngliche Kampflog-Farbsicherung unberührt und weist bei nicht unterstützten Clientsprachen für Kampflog-Zahlen auf die Grenze hin, statt Grün zu zeigen.
- Klassen-Buff-Warnungen (**NO AURA**, **NO SHADOWFORM**, **NO BATTLE SHOUT** und Co.) versuchen nach einem Ladebildschirm sauber neu, statt bis zum nächsten `/reload` aus zu bleiben.

## 1.13.0

- New under Items: **Loot** shows what you just looted and what a vendor pays for it. Hover a line for the item's tooltip. While it is on, the game's loot pop-ups and the loot feeds of EllesmereUI and Naowh Forever stay hidden. Off by default.

---

- Neu unter Items: **Beute** zeigt, was du gerade gelootet hast und was ein Händler dafür zahlt. Mit der Maus auf einer Zeile siehst du den Tooltip des Items. Solange sie an ist, bleiben die Beute-Einblendungen des Spiels und die Anzeigen von EllesmereUI und Naowh Forever ausgeblendet. Ab Werk aus.

## 1.12.2

- Freely placed displays now grow and shrink around their center. Docked displays stay together.
- Gold headings make tooltips easier to scan in the settings.

---

- Beim Vergrößern und Verkleinern bleibt die Mitte frei platzierter Anzeigen an ihrem Platz. Angedockte Anzeigen bleiben zusammen.
- In den Einstellungen heben sich die Überschriften der Tooltips jetzt in Gold vom übrigen Text ab.

## 1.12.1

- Class tiles are 5% smaller. The new 100% matches the old 95%. Tiles you moved stay in place.
- Retribution's **Proc Glow** stops as soon as you switch seals, even while you wait for your first Command stack.
- The gold border around ready Holy spells stays visible on all four sides at smaller sizes.
- A Frost Mage's **SNAP** no longer shines through **FROST** at two charges of Fingers of Frost.
- Fire Mages, Enhancement Shamans, Feral Cats and Shadow Priests now see just one glow when two spells are ready on the same card.

---

- Klassenkacheln sind 5 % kleiner. Die neuen 100 % entsprechen den bisherigen 95 %. Selbst verschobene Kacheln bleiben an ihrem Platz.
- Beim Vergelter erlischt der **Proc Glow** sofort beim Siegelwechsel, auch wenn du noch auf den ersten Command-Stack wartest.
- Der goldene Rand um bereite Heiligzauber bleibt auch bei kleineren Kacheln auf allen vier Seiten sichtbar.
- Beim Frostmagier leuchtet **SNAP** mit zwei Ladungen **Fingers of Frost** nicht mehr hinter **FROST** durch.
- Bei Feuermagiern, Verstärker-Schamanen, Katzen und Schattenpriestern leuchtet die Kachel nur einmal, wenn zwei Fähigkeiten gleichzeitig bereit sind.

## 1.12.0

- Class tiles have a bigger word, and every timer now sits inside its own field.
- Words like **COMMAND** now stand exactly in the middle of the tile.
- While you level, a spell you haven't learned yet leaves an empty field beside your tile instead of a gap.
- While you level, your tile only names spells you know. An Arcane Mage no longer sees **BLAST** before learning Arcane Blast.
- Your spec's page shows your tile in a fight and goes through its words, each with a line on what to do.
- **Everything OK?** replaces the **Combat Log** page. It shows whether your tile, combat log, nameplates and sounds are working, with a button where one click fixes it.
- **Layout → Share** turns your setup into one line of text. Paste somebody else's to use it, and one click brings yours back.
- **NO FOOD**, **NO SUNFRUIT** and the reminder to swap your mount trinket stay quiet in a fight, where you can't do any of it.
- **Layout → Tile Look** always shows your own spec's tile. A Shadow Priest saw the healer's there.
- Unlocked frames and **Preview** only show what your character has learned and you haven't switched off.
- **Ability Card** leaves out spells you haven't learned. They stay picked and are back once you respec. If none are left, your spec's own tile shows.
- An **Ability Card** docked to another frame no longer moves the tile of another class.
- Frames you moved to the edge stay fully on your screen when they get bigger, together with everything docked to them.
- **Proc Glow** now shines from behind your tile and no longer pushes the fields beside it away.
- **Side Tiles** under **Layout → Tile Look** now says which tiles **Free** lets you move on their own.
- The examples in the menu draw the nameplate as wide as yours, so a card's distance looks the way it does in a fight.
- Retribution: **Preview** now shows the seal you switched to once it says **SWING**.
- Retribution: A frame docked to your tile no longer covers the active seal or Vengeance.
- Arcane: **Mana Mode** is now called **Show CONSERVE** and offers **Auto**, **Never** and **Always**. Your choice stays.

---

- Klassenkacheln haben ein größeres Wort, und jede Zeit steht jetzt in ihrem eigenen Feld.
- Wörter wie **COMMAND** stehen jetzt genau in der Mitte der Kachel.
- Beim Leveln bleibt neben deiner Kachel für einen noch nicht gelernten Zauber ein leeres Feld statt einer Lücke.
- Beim Leveln nennt deine Kachel nur noch Zauber, die du kannst. Arkan-Magier sehen **BLAST** erst mit Arkanschlag.
- Auf der Seite deiner Spezialisierung siehst du deine Kachel im Kampf. Sie geht ihre Wörter durch, jedes mit einem Satz dazu.
- **Läuft alles?** ersetzt die Seite **Kampflog**. Dort siehst du, ob Kachel, Kampflog, Namensplaketten und Töne funktionieren, mit einem Knopf, wo ein Klick hilft.
- **Layout → Teilen** macht aus deinem Setup eine Zeile Text. Füg eine fremde ein, um sie zu übernehmen. Ein Klick holt deins zurück.
- **NO FOOD**, **NO SUNFRUIT** und die Erinnerung an dein Reit-Trinket schweigen im Kampf, weil du dort nichts davon ändern kannst.
- Auf deutschen Clients heißt die Reichweiten-Warnung jetzt **OUT OF MELEE**, passend zu den anderen Warnungen.
- **Layout → Kachel-Optik** zeigt immer die Kachel deiner eigenen Spezialisierung. Schattenpriester sahen dort die der Heiler.
- Entsperrte Rahmen und die **Vorschau** zeigen nur noch, was dein Charakter gelernt hat und was du nicht ausgeschaltet hast.
- Die **Eigene Kachel** lässt Zauber weg, die du nicht gelernt hast. Sie bleiben ausgewählt und sind nach dem Umskillen wieder da. Bleibt keiner übrig, siehst du die Kachel deiner Spezialisierung.
- Eine angedockte **Eigene Kachel** verschiebt nicht mehr die Kachel einer anderen Klasse.
- Rahmen, die du an den Rand geschoben hast, bleiben ganz im Bild, wenn sie größer werden, samt allem, was an ihnen angedockt ist.
- Der **Proc Glow** leuchtet jetzt hinter deiner Kachel hervor und schiebt die Felder daneben nicht mehr weg.
- **Seiten-Kacheln** unter **Layout → Kachel-Optik** nennt jetzt die Kacheln, die du mit **Frei** einzeln verschiebst.
- Die Beispiele im Menü zeigen die Namensplakette so breit wie deine. Der Abstand der Karten sieht dort jetzt aus wie im Kampf.
- Vergelter: Die **Vorschau** zeigt bei **SWING** jetzt das Siegel, zu dem du gewechselt hast.
- Vergelter: Ein Rahmen, den du an deiner Kachel andockst, verdeckt nicht mehr das aktive Siegel oder Rache.
- Arkan: Der **Mana-Modus** heißt jetzt **CONSERVE zeigen** und bietet **Auto**, **Nie** und **Immer**. Deine Wahl bleibt.

## 1.11.5

- If WoW can't load the lamp graphic, the **Pull Light** now uses a built-in circle so **SLOW** stays yellow and **STOP** stays red.
- To clear green squares after updating, type `/reload`. If you're updating from 1.10.0 or earlier, restart WoW once.

---

- Kann WoW die Lampengrafik nicht laden, nutzt die **Pull-Ampel** jetzt einen Kreis aus dem Spiel. So bleibt **SLOW** gelb und **STOP** rot.
- Siehst du nach dem Update grüne Kästchen, gib `/reload` ein. Wenn du von 1.10.0 oder älter kommst, starte WoW einmal neu.

## 1.11.4

- Shaman: **RE-DROP TOTEM** and **TOTEM OUT OF RANGE** now tell you who is out of range, you or another melee.
- Shaman: Part of that warning no longer stays on screen while everyone is in range.

---

- Schamane: **RE-DROP TOTEM** und **TOTEM OUT OF RANGE** sagen dir jetzt, wer zu weit weg steht, du oder ein anderer Nahkämpfer.
- Schamane: Von dieser Warnung bleibt kein Rest mehr stehen, wenn alle in Reichweite sind.

## 1.11.3

- The **Consumables** bar background now wraps only the icons in each row instead of covering empty spaces.

---

- Der Hintergrund der **Verbrauchsgüter**-Leiste umschließt jetzt nur noch die vorhandenen Symbole jeder Reihe statt leerer Felder.

## 1.11.2

- You can move while browsing `/hc`, even with a dropdown open.
- **Quick Bind** ends for both bars when you click **Done**, switch pages or close the menu.
- Trinket keys work with Shift, Ctrl or Alt, even if combat starts while you're binding keys.
- If you queue the same trinket for both slots, your last choice wins.
- Automatic trinket swaps pause while your talents are unavailable.
- Arcane Fire now uses your **Arcane** trinket and consumable lists. If a **Fire** list was active, HIVE copies it to **Arcane** on update unless you already have a list there.
- Frostfire's default **Ability Card** now shows Fire Blast in place of Ice Lance.
- If you edit your **Ability Card** mid-fight, the current icons keep counting charges until the new selection takes over after combat.
- Mana reminders update again when you turn class displays back on during a fight.
- The Pull Light follows the right healer when raid members change places.
- Switching between the dot and the traffic light uses less memory.
- Docked bars keep their spacing when you change the width of a tile or the number of icons per row.
- The PvP setting for hiding target debuffs now works when a duel starts with the same player targeted.

---

- Du kannst mit offenem `/hc` laufen, auch bei aufgeklappter Auswahlliste.
- **Tasten belegen** endet für beide Leisten, wenn du auf **Fertig** klickst, die Seite wechselst oder das Menü schließt.
- Trinket-Tasten funktionieren mit Umschalt, Strg oder Alt, auch wenn beim Belegen der Kampf beginnt.
- Merkst du dasselbe Trinket für beide Plätze vor, zählt deine letzte Wahl.
- Automatische Trinket-Wechsel warten, bis das Addon deine Talente wieder lesen kann.
- Arkan-Feuer nutzt jetzt die Trinket- und Verbrauchsgüterlisten von **Arkan**. War zuletzt eine **Feuer**-Liste aktiv, kopiert HIVE sie beim Update nach **Arkan**, sofern du dort noch keine hast.
- Bei Frostfeuer zeigt die **Eigene Kachel** standardmäßig Feuerschlag statt Eislanze.
- Änderst du die **Eigene Kachel** im Kampf, zählen die sichtbaren Symbole ihre Ladungen weiter. Nach dem Kampf wechselt die Auswahl.
- Schaltest du die Klassenanzeigen im Kampf wieder ein, reagieren die Manahinweise sofort auf deinen Manastand.
- Die Pull-Ampel erkennt den richtigen Heiler auch nach einem Platztausch im Raid.
- Der Wechsel zwischen Punkt und Ampel braucht weniger Speicher.
- Angedockte Leisten behalten ihren Abstand, wenn du eine Kachel verbreiterst oder die Zahl der Symbole pro Zeile änderst.
- Die PvP-Option blendet Ziel-Debuffs jetzt auch aus, wenn du deinen Duellgegner schon vor dem Start im Ziel hattest.

## 1.11.1

- With **MH+OH** selected, the second click or keypress now applies your sharpening stone to the other weapon. In combat, pick the weapon yourself.

---

- Mit **MH+OH** landet der zweite Schleifstein jetzt per Klick oder Taste auf der anderen Waffe. Im Kampf wählst du die Waffe selbst.

## 1.11.0

**One Ability Card for hybrid builds**

- You can now switch on a single centered **Ability Card** under your class page instead of stacking two spec tiles on top of each other (for example when tanking as Fury-Prot).
- Pick up to three priority cards in the middle and up to six smaller side fields on the left and right. The setting is off by default and saved per class, so turning it on for your Warrior leaves your other characters untouched.
- Restart WoW once after updating so the client loads the new file.

**Update-safe custom sounds**

- Drop your own `.ogg` or `.mp3` files into `Interface\AddOns\HIVECombatSounds\` and add them under **Sounds → Custom Sounds**. They appear in every sound dropdown right away and survive CurseForge and WoWUp updates without editing addon files.
- Restart WoW once after dropping new sound files so the client can play them.

**Small fixes**

- Searching for **Taunt**, **Spott**, **Growl**, or **Knurren** now jumps straight to your taunt card switch on Warriors and Druids.
- Druids who know Growl now always see the Growl sound under **Sounds**, even outside Bear spec.
- Consumables keybinds shorten arrow keys and mouse buttons before dropping modifiers, so bindings like `LEFT`, `CTRL-LEFT`, and `SHIFT-LEFT` stay distinct.
- The interrupt card tooltip no longer mentions the removed combat log toggle.

---

**Eine gemeinsame Fähigkeitskarte für Hybriden**

- Auf deiner Klassenseite gibt es jetzt optional eine einzelne zentrierte **Eigene Kachel**, statt zwei Spec-Kacheln übereinander zu stapeln (etwa beim Tanken als Furor-Schutz-Krieger).
- Du wählst bis zu drei Hauptkarten für die Mitte und bis zu sechs kleinere Seitenfelder links und rechts daneben. Der Schalter ist standardmäßig aus und gilt pro Klasse, deine anderen Charaktere bleiben also unverändert.
- Starte WoW nach dem Update einmal komplett neu, damit der Client die neue Datei lädt.

**Eigene Töne ohne Verlust beim Update**

- Leg eigene `.ogg`- oder `.mp3`-Dateien in `Interface\AddOns\HIVECombatSounds\` ab und füg sie unter **Töne → Eigene Töne** hinzu. Sie stehen sofort in jeder Tonauswahl und bleiben bei CurseForge- und WoWUp-Updates erhalten, ohne dass du Addon-Dateien anfassen musst.
- Nach dem Ablegen neuer Tondateien braucht WoW einmal einen Neustart, damit der Client sie abspielen kann.

**Kleine Korrekturen**

- Die Suche nach **Spott**, **Taunt**, **Knurren** oder **Growl** springt bei Krieger und Druide jetzt direkt zur Spott-Karte.
- Druiden mit Knurren sehen den Knurren-Ton unter **Töne** jetzt immer, auch außerhalb der Tank-Skillung.
- Tastenbelegungen bei Verbrauchsgütern kürzen Pfeil- und Maustasten, bevor Modifier wegfallen, sodass `LEFT`, `CTRL-LEFT` und `SHIFT-LEFT` unterscheidbar bleiben.
- Der Tooltip der Unterbrecher-Karte nennt den entfernten Kampflog-Schalter nicht mehr.

## 1.10.0

**Cleaner settings menu**

- Options that apply to your whole class, like Hammer of Wrath, Shaman totems and weapon imbues, or mana helpers, now sit once under the **All Specs** tab instead of repeating on every spec page.
- **Trinket Menu**, **Consumables** and **Raid Debuffs** now put your list right at the top. All sizes sit in one place under **Layout → Sizes**, with a shortcut in the page header.
- **Pre-Cast** and **Pull Light** now share **Pull Tools**, **Interrupts & Taunt** sit directly under **Warnings**, and **Extra Attacks** is now a single switch on **Proc Cards** instead of a separate tab.
- **Move mode** (`/hc unlock`) now fits on one row with a **Reset** button. The four extra combat log lines stay active automatically without separate switches.
- Shorter labels and cleaner tooltips across the menu, plus more natural German wording throughout.

**In-game display**

- **Pull Light** now uses flat, crisp lights instead of 3D lamp glow.
- **Consumables** drops the `!` badge on missing items and fits long keybinds inside the icon.
- **Raid Debuffs** moves the duration bar to the bottom edge with plain stack numbers, and **Multi-DoT** duration bars stay inside the icon instead of running under the timer.
- **Trinket Menu** moves the queued-swap badge to the bottom-left corner and drops the extra click text from the flyout.
- Fresh installs place the warning column without overlapping other panels on 1080p and start Shaman Windfury coverage in compact mode.

---

**Aufgeräumtes Einstellungsmenü**

- Optionen für die ganze Klasse, etwa Hammer des Zorns, Schamanen-Totems und Waffenverzauberungen oder Mana-Helfer, liegen jetzt einmal im Tab **Alle Specs** statt doppelt auf jeder Spec-Seite.
- Bei **Trinket-Menü**, **Verbrauchsgüter** und **Raid-Debuffs** steht deine Liste direkt ganz oben. Alle Größen liegen gebündelt unter **Layout → Größen**, mit direktem Sprung oben auf der Seite.
- **Pre-Cast** und **Pull-Ampel** teilen sich jetzt **Pull-Hilfen**, **Unterbrecher & Spott** stehen direkt unter **Warnungen**, und **Extra-Angriffe** ist ein einzelner Schalter unter **Proc-Karten** statt eines eigenen Reiters.
- Der **Verschiebe-Modus** (`/hc unlock`) passt jetzt in eine Zeile und hat einen **Zurücksetzen**-Knopf. Die vier Kampflog-Zusatzzeilen laufen still mit, ohne eigene Schalter.
- Kürzere Bezeichnungen, knappere Tooltips und natürlicheres Deutsch im gesamten Menü.

**Anzeigen im Spiel**

- Die **Pull-Ampel** ist jetzt flach und klar gezeichnet statt mit 3D-Glühen.
- Bei **Verbrauchsgüter** entfällt das `!`-Abzeichen auf fehlenden Items, und lange Tastenbelegungen bleiben sauber im Symbol.
- Bei **Raid-Debuffs** läuft der Balken jetzt am unteren Rand mit schlichten Stack-Zahlen, und bei **Multi-DoT** bleibt der Balken im Symbol statt unter die Zeit zu laufen.
- Das **Trinket-Menü** setzt das Abzeichen für vorgemerkte Wechsel nach unten links und spart sich den Hinweistext unten in der Auswahl.
- Neuinstallationen setzen die Warnspalte auf 1080p ohne Überlappung und starten die Windfury-Abdeckung beim Schamanen kompakt.

## 1.9.4

**Combat log repair**

- You clicked **Fix & /reload** and still got no cards? HIVE now notices when the reload loses your **My actions** filter again. The card then tells you how to find the addon behind it, or what to do if WoW isn't saving the filter.
- `/hc check` now shows whether the filter was lost during the reload or while your addons were starting.

---

**Kampflog-Reparatur**

- Du hast **Reparieren & /reload** geklickt und trotzdem keine Karten bekommen? HIVE merkt jetzt, wenn dein Filter **Meine Aktionen** beim Neuladen wieder verloren geht. Die Karte sagt dir dann, wie du das Addon dahinter findest, oder was hilft, wenn WoW den Filter nicht speichert.
- In `/hc check` steht jetzt, ob der Filter beim Neuladen verloren ging oder erst beim Start deiner Addons.

## 1.9.3

**Pre-Cast**

- The cue and sound for Immolate and Starfire now come 0.2 seconds later, and Arcane Blast comes 0.1 seconds later. All three hit as soon as the cast finishes, so the old timing could start the fight early.

---

**Pre-Cast**

- Bei Feuerbrand und Sternenfeuer kommen Hinweis und Ton jetzt 0,2 Sekunden später, bei Arkanschlag 0,1 Sekunden später. Alle drei Zauber treffen sofort nach dem Wirken. Mit dem alten Hinweis konntest du den Kampf zu früh starten.

## 1.9.2

**Shadow Priest**

- Mind Blast is back on the left and Shadow Word: Death on the right. You can see both cooldowns in Card and Row, even while you channel Mind Flay.
- In Row, the time left on Mind Flay now sits next to HOLD FLAY.

**More timers in Card and Row**

- Arms shows Mortal Strike and Overpower, Elemental shows Lightning Mastery and Chain Lightning, and Destruction shows Conflagrate and Shadowburn.
- Hunters can watch their hawks or Sniper shots beside the next shot. On a Rogue, Death Mark, Adrenaline Rush and Blade Flurry switch from time left to cooldown when they end.
- Mages, Feral Cats, healers and Holy Shock builds also get more spell timers. Active effects and charges still take priority.

**Skullflame Shield**

- SKULLFLAME shows the damage from Drain Life and Flamestrike. If another item could have dealt the same type of damage, HIVE skips that card.

---

**Schattenpriester**

- Gedankenschlag steht wieder links, Schattenwort: Tod rechts. In Karte und Zeile siehst du beide Abklingzeiten auch während Gedankenschinden.
- In der Zeile steht die Restzeit von Gedankenschinden direkt neben HOLD FLAY.

**Mehr Timer in Karte und Zeile**

- Als Waffenkrieger siehst du Tödlicher Stoß und Überwältigen, als Elementarschamane Blitzschlagbeherrschung und Kettenblitz, als Zerstörungshexer Feuersbrunst und Schattenbrand.
- Als Jäger behältst du neben dem nächsten Schuss deine Falken oder die verbleibenden Sniper-Schüsse im Blick. Beim Schurken wechselt die Anzeige für Todesmal, Adrenalinrausch und Klingenwirbel von der Restzeit zur Abklingzeit, sobald der Effekt endet.
- Auch Magier, Katzen, Heiler und Paladine mit Heiligem Schock bekommen zusätzliche Timer. Laufende Effekte und Ladungen haben weiter Vorrang.

**Schädelflammenschild**

- SKULLFLAME zeigt dir den Schaden von Lebensentzug und Flammenstoß. Kommt für denselben Schaden ein anderer Gegenstand infrage, bleibt die Karte aus.

## 1.9.1

- **Consumables** · Outside combat, the last visible warning now counts the other missing or expiring buffs. If you see `NO FOOD` and `NO CHILI +10 more`, check your bar for the other ten.
- **Trinket Menu** · Removing the trinket marked **Stop** keeps everything below it out of Auto-Queue. If you remove the only trinket above the line, auto-swap turns off for that slot.

---

- **Verbrauchsgüter** · Außerhalb des Kampfs zeigt der letzte sichtbare Hinweis, wie viele Buffs noch fehlen oder bald auslaufen. Steht dort `NO FOOD` und `NO CHILI +10 weitere`, findest du die übrigen zehn auf deiner Leiste.
- **Trinket-Menü** · Wenn du das Trinket mit der **Stopp**-Marke entfernst, bleiben alle darunter von der Automatik ausgeschlossen. Entfernst du das einzige Trinket über der Linie, schaltet sich die Automatik für diesen Platz aus.

## 1.9.0

**Please restart WoW completely after this update.** It comes with new image files. Your settings and positions stay as they are.

**New settings menu**

- `/hc` has a new dark look and opens faster. Most pages show you what a setting does right above it.
- **Back and forward** arrows take you to where you were, including your spot on the page.
- **Search** shows the current value next to each result. Use the arrow keys or Tab, then Enter.
- **Crit Style** · See all four styles side by side in the colour of your main card and click the one you like.
- **Layout → Sizes** · Click a name to preview that part at its real size.
- **Class Guide** · Click any spec to go straight to it.
- Long font and sound lists have their own search.

**Trinket Menu**

- More than twelve trinkets in your bags? You can now page through all of them, in the list and in the priority editor.
- Cooldowns in the open list keep counting down.
- Auto-Queue could pick the wrong trinket right after you sorted your bags, or still swap after you had paused it. Both are fixed. After a loading screen it waits five seconds.
- If the list re-sorts while you're clicking, you no longer equip the trinket that slipped under your mouse.
- **Clear List** and copying over a list you've already set up ask for a second click.

**Also fixed**

- Changing sizes over and over used up more and more memory until you logged out.
- Without a target, the preview cards could cover your warnings.

---

**Bitte starte WoW nach dem Update einmal komplett neu.** Es sind neue Bilddateien dabei. Deine Einstellungen und Positionen bleiben, wie sie sind.

**Neues Einstellungsmenü**

- `/hc` hat einen neuen, dunklen Look und öffnet schneller. Auf den meisten Seiten siehst du direkt darüber, was eine Einstellung bewirkt.
- Mit den Pfeilen für **Zurück und Vorwärts** landest du wieder da, wo du warst, auch an derselben Stelle der Seite.
- Die **Suche** zeigt neben jedem Treffer den aktuellen Wert. Mit Pfeiltasten oder Tab auswählen, mit Enter öffnen.
- **Crit-Stil** · Du siehst alle vier Stile nebeneinander in der Farbe deiner Hauptkarte und klickst einfach deinen Favoriten an.
- **Layout → Größen** · Klick auf einen Namen, dann siehst du diese Anzeige in echter Größe.
- **Klassenübersicht** · Ein Klick auf eine Spielweise bringt dich direkt hin.
- Lange Listen mit Schriften und Tönen haben eine eigene Suche.

**Trinket-Menü**

- Mehr als zwölf Trinkets in den Taschen? Du kannst jetzt durch alle blättern, in der Auswahl und im Editor für die Prioritäten.
- In der offenen Auswahl laufen die Abklingzeiten weiter.
- Die Automatik konnte direkt nach dem Taschensortieren das falsche Trinket anlegen oder noch wechseln, obwohl du sie pausiert hattest. Beides ist behoben. Nach einem Ladebildschirm wartet sie fünf Sekunden.
- Sortiert sich die Auswahl um, während du klickst, legst du nicht mehr das Trinket an, das gerade unter die Maus gerutscht ist.
- **Liste leeren** und das Überschreiben einer eingerichteten Liste brauchen einen zweiten Klick.

**Außerdem behoben**

- Wer oft an den Größen gedreht hat, verbrauchte bis zum Ausloggen immer mehr Speicher.
- Ohne Ziel konnten die Beispielkarten deine Warnungen verdecken.

## 1.8.4

- **Combat log repair** · If **My actions** needed a repair while the combat log was on **What happened to me?**, HIVE only offered to switch back, and you still got no cards. Now you get **Fix & /reload** right away. One click repairs the filter and selects it. It also turns off **Show Timestamp**, which used to stop your numbers without a card telling you.
- Still no cards after that? Please send me a fresh `/hc check`. It now lists everything that's wrong with the filter and whether the last repair went through.
- **Oil of Immolation** · Under **Potions & Buffs**, you now see how many seconds it has left, right next to your combat potions.
- **Rogue** · In the **Row** layout, Death Mark is back in its place: grayed out until you use it, with its cooldown on the icon. Venom, Adrenaline Rush and Blade Flurry stay visible there, too.

---

- **Kampflog-Reparatur** · War **Meine Aktionen** kaputt und im Kampflog gerade ein anderer Filter gewählt, bot HIVE nur das Umschalten an. Karten gab es danach trotzdem keine. Jetzt kommt gleich **Reparieren & /reload**. Ein Klick repariert den Filter und wählt ihn aus. Er nimmt auch den Zeitstempel heraus. Der hat die Zahlen bisher gestoppt, ohne dass eine Karte darauf hingewiesen hat.
- Immer noch keine Karten? Dann schick mir bitte einen neuen `/hc check`. Darin steht jetzt alles, was am Filter nicht stimmt, und ob die letzte Reparatur geklappt hat.
- **Öl des Feuerbrandes** · Bei **Tränke & Buffs** siehst du jetzt neben deinen Kampftränken, wie viele Sekunden es noch läuft.
- **Schurke** · In der **Zeile** ist Death Mark wieder an seinem Platz: ausgegraut, bis du es benutzt, mit der Abklingzeit auf dem Symbol. Auch Venom, Adrenalinrausch und Klingenwirbel bleiben dort sichtbar.

## 1.8.3

- **Fury** · With one-handed weapons, the tile suggests switching to Battle Stance for OP or SPEAR up to 35 rage. Against a single target, Execute takes priority over both as soon as you can afford it. Fighting a pack? Turn on **Multiple enemies** under Fury to put Whirlwind first.
- **Arms** · The tile suggests switching for Overpower at 5–30 rage. Already in Battle Stance? You can still use Overpower above 30.

---

- **Furor** · Mit Einhandwaffen zeigt die Kachel den Wechsel in die Kampfhaltung für OP oder SPEAR bis 35 Wut an. Am Einzelziel geht Hinrichten vor beiden, sobald die Wut reicht. Bei Gruppen kannst du unter Furor **Mehrere Gegner** einschalten. Dann kommt Wirbelwind zuerst.
- **Waffen** · Für Überwältigen empfiehlt die Kachel den Wechsel bei 5 bis 30 Wut. Bist du schon in Kampfhaltung, bleibt Überwältigen auch über 30 Wut verfügbar.

## 1.8.2

- **Retribution Paladin** · When Windfury and Hand of Justice proc together, your seal cards could disappear. With **Single Hits** on, a separate Command proc now gets its own card alongside the Righteousness release. With it off, you see just the release.
- Switching targets mid-swing could show **0/3** even when Command hit. HIVE now leaves the count off when it can't tell how many copies landed.
- **Windfury Totem** · On a Paladin, the card could pick up damage from Rotcleaver or Hammer of Wrath. It now keeps the Windfury hit or shows **Dodge** when the target dodges both Command and Windfury.

---

- **Vergelter-Paladin** · Wenn Windfury und Hand of Justice gleichzeitig auslösten, konnten deine Siegelkarten fehlen. Mit **Einzelne Treffer** bekommt der zusätzliche Command-Proc jetzt eine eigene Karte neben der Righteousness-Entladung. Schaltest du die Option aus, siehst du nur die Entladung.
- Beim Zielwechsel konnte **0/3** erscheinen, obwohl Command getroffen hatte. Ist die Zahl der gelandeten Kopien unklar, lässt HIVE die Angabe jetzt weg.
- **Windfury Totem** · Beim Paladin konnte auf der Karte der Schaden von Rotcleaver oder Hammer des Zorns stehen. Jetzt bleibt der Windfury-Treffer auf der Karte. Weicht das Ziel sowohl Command als auch Windfury aus, siehst du den Ausweicher.

## 1.8.1

**Missing class tiles** · Since 1.5.2, you could see a black box or lose your tile entirely when you entered combat. I fixed the way HIVE puts the spell icon on the tile for Rogues, Shadow Priests, Fury Warriors, Feral Druids and Elemental Shamans. The fix covers both Card and Row.

Your settings can stay as they are. If you're updating from before 1.8.0, please restart WoW completely. If your tile still disappears, please send me the text from `/hc check` during that fight.

---

**Fehlende Klassenkacheln** · Seit 1.5.2 konnte beim Pull ein schwarzes Feld stehen bleiben oder die Kachel ganz fehlen. Ich habe den Fehler beim Einsetzen des Zaubersymbols für Schurken, Schattenpriester, Furor-Krieger, Wildheitsdruiden und Elementar-Schamanen behoben. Der Fix gilt für Karte und Zeile.

Deine Einstellungen kannst du so lassen. Kommst du von einer Version vor 1.8.0, starte WoW bitte einmal komplett neu. Fehlt deine Kachel weiterhin, schick mir bitte den Text von `/hc check` direkt aus dem Kampf.

## 1.8.0

Please restart WoW completely after this update. A `/reload` isn't enough this time.

- **The row layout is back.** Two icons with the word between them, for every class. The gold corners show which one to press. Go to Layout → Tile Look → Layout and pick **Row**. **Card** stays the default.
- **Crits stand out.** The hit that crit gets a small spark right at its number, Windfury included. If you'd rather have an underline, a CRIT tag or just the bigger number, pick it under Proc Cards → **Crit Style**. A crit from your active seal is marked too, up in the headline.
- Big crits no longer slide up into the headline.
- **Retribution** · You now see how long your stored seals last while you wait for the swing. JUDGE switches to TWIST one second before your next swing, so you don't miss it.
- **Trinket Menu** · Both trinkets share one frame. If you liked the gap, set it with **Space Between**.
- **Protection Paladin** · Redoubt and Reckoning are gone from the tile. They work on their own, there's nothing to press.
- **Combat log repair** · If MSBT picked its own filter while your UI reloaded, the repair button did nothing. Now it goes through, and MSBT keeps its filter.
- **New here?** A fresh install now starts with the setup I play with myself, Trinket Menu included. If you're updating, everything stays exactly where you put it.

---

Bitte starte WoW nach diesem Update einmal komplett neu. Ein `/reload` reicht diesmal nicht.

- **Die Zeile ist zurück.** Zwei Symbole mit dem Wort dazwischen, für jede Klasse. Die goldenen Ecken zeigen dir, welches dran ist. Unter Layout → Kachel-Optik → Layout wählst du **Zeile**. **Karte** bleibt der Standard.
- **Crits fallen jetzt auf.** Der kritische Treffer bekommt einen kleinen Funken direkt an seiner Zahl, auch bei Windfury. Lieber ein Unterstrich, ein CRIT-Schild oder nur die größere Zahl? Das stellst du unter Proc-Karten → **Crit-Stil** ein. Auch ein Crit deines aktiven Siegels ist oben in der Überschrift markiert.
- Große Crits rutschen nicht mehr in die Überschrift.
- **Vergelter-Paladin** · Du siehst jetzt auch beim Warten auf den Schlag, wie lange deine gespeicherten Siegel noch halten. JUDGE springt eine Sekunde vor deinem nächsten Schlag auf TWIST um, damit du ihn nicht verpasst.
- **Trinket-Menü** · Beide Trinkets teilen sich einen Rahmen. Mochtest du die Lücke, stellst du sie über **Abstand** wieder ein.
- **Schutz-Paladin** · Redoubt und Reckoning sind aus der Kachel raus. Sie wirken von selbst, zu drücken gibt es da nichts.
- **Kampflog reparieren** · Hat MSBT beim Neuladen seinen eigenen Filter gewählt, tat der Reparaturknopf nichts. Jetzt klappt es, und MSBT behält seinen Filter.
- **Neu dabei?** Eine frische Installation startet jetzt so, wie ich selbst spiele, mit Trinket-Menü. Beim Update bleibt alles genau da, wo du es hingestellt hast.

## 1.7.1

- **Right Tusk of Umbrinoth** gets a damage card when its Shadowflame hits a demon. Wearing both tusks? They hit with the same kind of damage, so the card stays hidden.
- **The Lobotomizer** shows the damage from Brain Damage. Shadow Oil or another Shadow weapon can make the hit hard to tell apart, so the card sits those fights out.
- **Enhancement Shaman** · Both versions of Ghost Wolf now reset the main-hand timer in `/hc check`.

---

- **Right Tusk of Umbrinoth** zeigt dir den Schattenflammentreffer gegen Dämonen. Trägst du beide Stoßzähne, bleibt die Karte aus, weil sich die Treffer nicht unterscheiden lassen.
- **The Lobotomizer** bekommt eine Karte für Brain Damage. Mit Schattenöl oder einer zweiten Waffe, die Schattenschaden auslöst, bleibt sie aus.
- **Verstärker-Schamane** · Bei beiden Varianten von Geisterwolf beginnt die Schwungzeit der Haupthand in `/hc check` wieder von vorn.

## 1.7.0

- **Survival Hunter** · Missed your trap? Once you're back in shooting range, the tile goes back to SHOOT. It checks whether your main hand can swing before the next Auto Shot and remembers if you've queued Raptor Strike.
- Your shots and TRAP wait until Volley ends, even when you start the pull with it.
- Ranged Survival hunters with Expose Prey used to get a blank spot. You now see ARCANE or AIMED alongside the time until your next Auto Shot.
- Raptor Strike, Auto Shot and your trap each have a spot again. The line under Raptor Strike follows your swing. Choose **4 Icons** for a separate swing timer or **Compact** for one icon.
- **Raptor Strike** gets a damage card when HIVE can match the swing to a hit. With Weave Cards on, the hit appears there when the next Auto Shot comes in time.
- **Multi-DoT** · Under Layout → Placement, turn on **DoTs on other targets**. A movable list shows which of your DoTs or bleeds ends first on up to four other enemies with visible nameplates. Move it with `/hc unlock`.
- Attack cues like WRATH and REVENGE go dark when you clear your target. Your stacks and Shield Block timer stay in view.
- **Protection Paladin** · SHIELD x2 means there's time for two Holy Strikes if you cast Holy Shield now and the charges last. The blue line tracks spell block. In Auto, TAUNT appears when your target gets loose. Redoubt and Reckoning are off on fresh installs. Your settings carry over.
- **Warrior** · On Arms, Reckless Swings shares a row with Mortal Strike and Rend. The timer turns amber in the last 1.5 seconds of Rend. You can turn it on for Fury and Protection too. Shield Block charges stay visible beside Revenge.
- **Rogue** · SHANK takes priority over RUSH. Adrenaline Rush and Blade Flurry count down on either side.
- **Restoration Shaman** · CH +50% checks whether Chain Heal can still land after your current cast. When you need Mana Tide, Riptide keeps ticking on the right.
- **Mage, warlock and druid** · Procs you can use after your cast stay in view. Arcane Fire keeps Heating Up beside the Arcane tile. WRATH takes your current cast into account, HOLD waits for the last tick of Arcane Missiles, and BRAND shows the last 2.5 seconds when you can refresh it.
- **Shadow Priest** · While you're moving, a ready Mind Blast no longer hides Shadow Word: Death. The health warning still comes first.

---

- **Survival-Jäger** · Falle verpasst? Sobald du wieder in Schussweite bist, steht auf der Kachel SHOOT. HIVE prüft, ob dein nächster Schlag noch vor dem Auto Shot landet und ob du Raptorstoß schon vorgewählt hast.
- Wenn du mit Salve pullst, warten die Hinweise für Schüsse und Fallen bis zum letzten Tick.
- Wenn du Survival auf Distanz spielst, konnte deine Kachel mit Expose Prey ganz fehlen. Jetzt siehst du neben ARCANE oder AIMED die Zeit bis zum nächsten Auto Shot.
- Raptorstoß, Auto Shot und deine Falle haben wieder feste Plätze. Die Linie unter Raptorstoß zeigt den Schwung deiner Haupthand. Mit **4 Symbolen** bekommt der Schwung eine eigene Uhr. **Kompakt** zeigt nur ein Symbol.
- **Raptorstoß** bekommt eine Schadenskarte, wenn HIVE den Treffer zuordnen kann. Hast du Weave-Karten an und der nächste Auto Shot kommt rechtzeitig, steht der Treffer dort.
- **Multi-DoT** · Unter Layout → Platzierung kannst du **DoTs auf weiteren Zielen** einschalten. Die Liste zeigt für bis zu vier weitere Gegner mit sichtbarer Namensplakette, was von deinen DoTs und Blutungen zuerst ausläuft. Mit `/hc unlock` verschiebst du sie.
- Wenn du dein Ziel abwählst, gehen WRATH und REVENGE aus. Deine Stapel und die Zeit für Schildblock bleiben sichtbar.
- **Schutzpaladin** · Bei SHIELD x2 passen zwei Holy Strikes ins nächste Schild, wenn du es jetzt aktivierst und die Ladungen reichen. Die blaue Linie zeigt den Zauberblock. Auf Auto erscheint TAUNT, wenn dein Ziel ausbricht. Redoubt und Reckoning sind bei Neuinstallationen aus. Deine Einstellungen bleiben erhalten.
- **Krieger** · Als Waffenkrieger siehst du links Reckless Swings und rechts Verwunden. Die letzten 1,5 Sekunden der Blutung sind gelb. Für Furor und Schutz kannst du den Timer zuschalten. Neben Rache bleiben die Ladungen von Schildblock sichtbar.
- **Schurke** · SHANK kommt vor RUSH. Links läuft Adrenalinrausch weiter, rechts Klingenwirbel.
- **Heilschamane** · CH +50% berücksichtigt, ob Kettenheilung nach deinem laufenden Zauber noch rechtzeitig ankommt. Brauchst du Manaflut, läuft die Zeit für Springflut rechts weiter.
- **Magier, Hexer und Druiden** · Procs, die du erst nach dem laufenden Zauber nutzen kannst, bleiben im Blick. Bei Arkan und Feuer steht Aufheizen neben der Arkan-Kachel. WRATH rechnet die restliche Zauberzeit mit ein. HOLD bleibt bis zum letzten Tick der Arkangeschosse. Bei BRAND siehst du die letzten 2,5 Sekunden, wenn du das Mal erneuern kannst.
- **Schattenpriester** · Beim Laufen verdeckt ein bereiter Gedankenschlag den Hinweis auf Schattenwort: Tod nicht mehr. Die Warnung bei wenig Leben hat weiter Vorrang.

## 1.6.0

- Three proc cards now take up 34 fewer pixels next to a nameplate at the default size. There's more space between the name and the damage.
- Crits keep their damage color, even on a second target. If one of your two Windfury hits crits, only that number gets bigger.
- When you see **TWIST**, the seconds below it tell you how long you have before your stored seals expire.
- **NO SEAL** takes the top spot. **NO BLESSING** and **NO AURA** sit side by side when they fit.
- To see how long your flasks, food and oils have left, try **Consumables → Look → Buff Timer → Below**. Your keys move to the top left of each icon. Rows without timers stay short.

New installs use **Below**. Your current choice stays as it is.

---

- Drei Proc-Karten brauchen neben der Namensplakette bei Standardgröße 34 Pixel weniger Platz. Zwischen Name und Schaden bleibt mehr Luft.
- Crits behalten ihre Schadensfarbe, auch auf Nebenzielen. Wenn von zwei Windfury-Treffern nur einer kritisch trifft, wird auch nur diese Zahl größer.
- Unter **TWIST** siehst du, wie viele Sekunden dir noch bleiben, bis deine gespeicherten Siegel verfallen.
- **NO SEAL** steht oben. **NO BLESSING** und **NO AURA** teilen sich eine Zeile, wenn Platz ist.
- Du möchtest die Restzeit für Fläschchen, Essen und Öle unter dem Symbol sehen? Wähle **Verbrauchsgüter → Aussehen → Buff-Timer → Darunter**. Die Taste rückt nach links oben. Reihen ohne Timer bleiben schmal.

Bei einer Neuinstallation ist **Darunter** voreingestellt. Deine bisherige Auswahl bleibt erhalten.

## 1.5.6

- **Missing class tiles** · If your talents or spellbook were still loading at login or after a spec change, your tile could stay blank for the whole fight. HIVE now checks again on all nine classes. If you pull in the meantime, it finishes setting up after combat.
- If your tile is still missing, run `/hc check` during the fight. Please send me the text along with your spec and whether you'd just logged in or switched specs.

---

- **Fehlende Klassenkacheln** · Waren deine Talente oder dein Zauberbuch beim Einloggen oder nach einem Spec-Wechsel noch nicht geladen, konnte die Kachel den ganzen Kampf lang fehlen. HIVE prüft jetzt bei allen neun Klassen noch einmal nach. Wenn du vorher pullst, holt HIVE das nach dem Kampf nach.
- Fehlt die Kachel weiterhin, gib bitte im Kampf `/hc check` ein. Schick mir den Text mit deinem Spec und schreib kurz dazu, ob du dich gerade eingeloggt oder den Spec gewechselt hast.

## 1.5.5

Two players reported seeing only a black box. I couldn't reproduce it in game, so I fixed three places that could cause it:

- **Hunter** · Since 1.5.2, Auto Shot is the only icon on the weave tile while it says **SHOOT**, so without that icon all you'd see is a black box. The tile now brings its own Auto Shot icon.
- **Missing icon** · If the game didn't hand over a spell's icon right away, the tile could stay black. Now it shows a question mark and gets the icon as soon as the game has it.
- **Interrupted setup** · If something went wrong while a class tile was being built, its black background could stay on your screen. Now an unfinished tile stays hidden.

If you still see a black box, run `/hc check` while it's there and send me the text with your class.

---

Zwei Spieler haben gemeldet, dass HIVE nur ein schwarzes Feld zeigt. Im Spiel ließ sich das nicht nachstellen, daher habe ich drei passende Stellen behoben:

- **Jäger** · Seit 1.5.2 ist Automatischer Schuss das einzige Symbol auf der Weave-Kachel bei **SHOOT**. Fehlte das Symbol, blieb nur ein schwarzes Feld. Die Kachel bringt ihr eigenes Symbol mit.
- **Fehlendes Symbol** · Lieferte das Spiel ein Zaubersymbol nicht sofort, konnte die Kachel schwarz bleiben. Jetzt steht dort ein Fragezeichen, bis das Spiel das Symbol nachreicht.
- **Abgebrochener Aufbau** · Ging beim Aufbau einer Klassenkachel etwas schief, konnte ihr schwarzer Hintergrund auf dem Bildschirm stehen bleiben. Eine unfertige Kachel bleibt jetzt ausgeblendet.

Siehst du weiterhin ein schwarzes Feld, gib direkt dabei `/hc check` ein und schick mir den Text mit deiner Klasse.

## 1.5.4

Protection Paladins no longer see empty placeholders, Vengeance now shows in the unlocked layout, and the remaining seconds for Redoubt and Vengeance sit above the icons instead of being crammed next to the stack count. In the Retribution tab, 0/21/30 builds now see Holy Shield instead of an inactive twist preview.

---

Schutz-Paladine sehen keine leeren Platzhalter mehr, Rache erscheint jetzt auch beim Verschieben, und die Restzeit von Verschanzen und Rache steht über den Symbolen statt gequetscht neben den Stacks. Im Vergelter-Reiter sehen 0/21/30-Skillungen jetzt Heiligen Schild statt einer inaktiven Twist-Vorschau.

## 1.5.3

Protection Paladins, your bar is whole again: I fixed the empty slot to the right of Holy Shield in the class preview, along with the numbers that showed up in-game without a visible icon.

---

Schutz-Paladine, eure Leiste ist wieder vollständig: Das leere Feld rechts neben Heiliger Schild in der Klassenvorschau ist weg, ebenso die Zahlen, die im Spiel ohne sichtbares Symbol erschienen.

## 1.5.2

All nine classes get new tiles, and Retribution learns when to judge.

- **New tiles for every class:** One big icon with a word above it shows which button comes next, or which short window is running and for how long. Stacks, procs and short windows sit beside it. Plain cooldowns are gone, your action bar already has those. Tanks and healers get the new tiles, too.
- **Tile size goes back to 100 % once, for every class:** The new tiles are drawn for it. Your tile stays where you put it, and you can change the size again under **Layout**.
- **If you already use Twist:** The highlight and what's shown on the bar go back to their defaults once, too. If you had moved the holy spells or Vengeance away from the tile, they're back beside it. Your seals and your pattern stay. The card is the only layout now, the old column is gone.
- **Retribution tells you when to judge:** Once all your copies are stored, the tile says **JUDGE** if Judgement is ready, then **TWIST**. A gray countdown means it's ready in a moment and still fits in before your next swing. If Judgement is crossed out in red, save it for Seal of Command, it hits harder with that seal.
- **A new look for Twist:** Your seal with its time on the left, the tile in the middle, Vengeance on the right, all the same height and without gaps. Every copy you store lights up a gold mark. The bar is there as soon as the fight begins, not only with your first swing.
- **It follows your pattern:** At **3 / 1**, Judgement is crossed out while Seal of Righteousness is up. At **3 / 3**, the red line only comes shortly before the switch. If you twist with Seal of Fury, it stays there so you don't taunt by accident.
- **Faster off the pull:** Right after you judge Seal of the Crusader, the tile asks for Seal of Command. The sooner it's up, the sooner your swings count for the twist.
- **SWING only where you need it:** It shows on the seal you swing with once. Back on your main seal, the count simply starts at zero.
- **Protection Paladin:** While Holy Shield is up, the top of the tile belongs to your spell block and its seconds. Holy Strike has its own icon that turns gold when it's time, and Judgement and Swift Judgement share one small **TAUNT** tile.
- **Warrior and bear tanks:** Your single-target taunt and your group taunt each keep their own place. If Taunt is on cooldown and Mocking Blow is ready, you see Mocking Blow there.
- **Gold means press, green means running:** That's the same for every class now. Gold asks for a button, green shows a bonus that's running, like **VENOM** or **FREE**. If your target is too far away, many attacks go dark instead of asking for a hit you can't land.
- **Better at picking your next button:** Marksmanship goes Arcane, Aimed, then Sniper. Frost waits for your Frostbolt before it says **LANCE**. Balance shows **WRATH** while your last Starfire is still casting. Enhancement puts a missing Flame Shock first. Fury gets **OP** for Overpower, Beast Mastery gets **AIMED** when nothing better is up.
- **Pick what's on the bar:** Active Seal, Judgement and Vengeance each have their own switch.
- **Holy spells stay centered:** Hammer of Wrath, Exorcism and Holy Wrath no longer leave a gap at one side.
- **Damage cards keep their color:** Names like **COMMAND** or **ROTCLEAVER** now keep one color, however many copies go off. The numbers still get warmer with more copies, and crits stay white and a bit larger.
- **Trinkets, easier to read:** A ready trinket gets a small green dot instead of the thin gold border, and one on cooldown goes gray. The dot is under **Trinket Menu → Mark Ready Trinkets**.
- **Fear Ward at a glance:** When a priest puts Fear Ward on you, you get a small icon with the time left. It's gone as soon as a fear uses it up. **Procs & Potions** is now called **Potions & Buffs**, and that's where you switch it off. If the icons are too small for you, make them bigger under **Layout → Sizes**.
- **Room for three icons:** If you made your warnings smaller, they no longer cover the third proc or buff icon, as long as your screen has the space.

---

Alle neun Klassen bekommen neue Kacheln, und Vergelter sehen, wann sie richten sollen.

- **Neue Kacheln für alle Klassen:** Ein großes Symbol mit einem Wort darüber zeigt dir, welcher Knopf jetzt dran ist oder welches kurze Zeitfenster gerade läuft und wie lange noch. Daneben stehen Stapel, Procs und kurze Zeitfenster. Reine Abklingzeiten sind raus, die zeigt dir schon deine Aktionsleiste. Tanks und Heiler bekommen die neuen Kacheln auch.
- **Die Kachelgröße springt einmal auf 100 %, bei allen Klassen:** Dafür sind die neuen Kacheln gezeichnet. Deine Kachel bleibt, wo du sie hingestellt hast, und die Größe änderst du jederzeit wieder unter **Layout**.
- **Wenn du Twist schon benutzt:** Auch das Leuchten und das, was in der Leiste steht, springen einmal auf Standard. Hattest du die heiligen Zauber oder Rache von der Kachel gelöst, stehen sie wieder daneben. Deine Siegel und dein Muster bleiben. Es gibt nur noch die Karte, die alte Spalte ist weg.
- **Vergelter sehen, wann sie richten sollen:** Sind alle Kopien gespeichert, zeigt die Kachel **JUDGE**, wenn Richturteil bereit ist, danach **TWIST**. Ein grauer Countdown heißt: Es ist gleich so weit und passt noch vor deinen nächsten Schlag. Ist Richturteil rot durchgestrichen, heb es dir für Siegel des Befehls auf, damit trifft es härter.
- **Neuer Look für den Twist:** Links dein Siegel mit der Restzeit, in der Mitte die Kachel, rechts Rache, alles auf einer Höhe und ohne Lücken. Jede gespeicherte Kopie lässt eine goldene Marke aufleuchten. Die Leiste ist ab Kampfbeginn da, nicht erst ab deinem ersten Schlag.
- **Passt zu deinem Muster:** Bei **3 / 1** ist Richturteil durchgestrichen, solange Siegel der Rechtschaffenheit aktiv ist. Bei **3 / 3** kommt der rote Strich erst kurz vor dem Wechsel. Twistest du mit Seal of Fury, bleibt er stehen, damit du nicht aus Versehen spottest.
- **Schneller aus dem Pull:** Direkt nach dem Richten mit Siegel des Kreuzfahrers verlangt die Kachel Siegel des Befehls. Je eher es aktiv ist, desto eher zählen deine Schläge für den Twist.
- **SWING nur, wo du es brauchst:** Es kommt nur noch auf dem Siegel, mit dem du einmal zuschlägst. Zurück auf deinem Hauptsiegel beginnt die Zählung einfach bei null.
- **Schutz-Paladin:** Solange Heiliger Schild steht, gehört der Kopf der Kachel deinem Zauberblock mit seinen Sekunden. Holy Strike hat ein eigenes Symbol, das gold wird, wenn es so weit ist. Richturteil und Swift Judgement teilen sich eine kleine **TAUNT**-Kachel.
- **Krieger- und Bären-Tanks:** Dein Einzelspott und dein Gruppenspott behalten je einen festen Platz. Ist Spott auf Abklingzeit und Spöttischer Schlag bereit, siehst du dort Spöttischer Schlag.
- **Gold heißt drücken, Grün heißt läuft:** Das gilt jetzt bei allen Klassen. Gold will einen Knopf von dir, Grün zeigt einen laufenden Vorteil wie **VENOM** oder **FREE**. Ist dein Ziel zu weit weg, werden viele Angriffe dunkel, statt etwas zu verlangen, das nicht trifft.
- **Der nächste Knopf stimmt öfter:** Treffsicherheit nimmt erst Arcane, dann Aimed, dann Sniper. Frost wartet auf deinen Frostblitz, bevor **LANCE** kommt. Gleichgewicht zeigt **WRATH**, während dein letztes Sternenfeuer noch zaubert. Beim Verstärker kommt ein fehlender Flammenschock zuerst. Furor bekommt **OP** für Überwältigen, Tierherrschaft **AIMED**, wenn gerade nichts Besseres geht.
- **Du bestimmst, was in der Leiste steht:** Aktives Siegel, Richturteil und Rache haben je einen eigenen Schalter.
- **Heilige Zauber bleiben mittig:** Hammer des Zorns, Exorzismus und Heiliger Zorn lassen an keiner Seite mehr eine Lücke.
- **Schadenskarten behalten ihre Farbe:** Namen wie **COMMAND** oder **ROTCLEAVER** haben jetzt immer dieselbe Farbe, egal wie viele Kopien auslösen. Die Zahlen werden mit mehr Kopien weiterhin wärmer, Crits bleiben weiß und etwas größer.
- **Trinkets besser zu erkennen:** Ein bereites Trinket bekommt einen kleinen grünen Punkt statt des dünnen Goldrahmens, eins mit Abklingzeit wird grau. Den Punkt findest du unter **Trinket-Menü → Bereite Trinkets markieren**.
- **Furchtzauberschutz auf einen Blick:** Gibt dir ein Priester Furchtzauberschutz, siehst du ein kleines Symbol mit der Restzeit. Sobald ein Fear ihn verbraucht, ist es weg. **Procs & Tränke** heißt jetzt **Tränke & Buffs**, dort kannst du es auch ausschalten. Sind dir die Symbole zu klein, mach sie unter **Layout → Größen** größer.
- **Platz für drei Symbole:** Hast du deine Warnungen verkleinert, verdecken sie das dritte Proc- oder Buff-Symbol nicht mehr, solange dein Bildschirm genug Platz hat.

## 1.5.1

Healing potions and some spells start your melee swing over. Now HIVE Combat knows that, too.

- **What was wrong:** After a healing potion, Repentance, Riptide, Totemic Call and a few more, the addon kept counting the old swing. Until your next hit it could be off by up to a whole swing.
- **Retribution:** If Judgement still fits in after one of these, the tile now says **JUDGE** instead of sending you to **TWIST** too early.
- **Enhancement:** The seconds and the bar of your two-hander start over with the cast.
- **Survival Hunter:** When you weave, **HIT** for Raptor Strike waits for the swing that is really next. With two weapons only your main hand counts, because Raptor Strike goes with that one.
- **Trinket Menu, tidied up:** Keys and riding on the left, look and list on the right, automatic swaps below. Less scrolling, and **Quick Bind** has its own row.
- **A quick `/reload` is enough** if you're coming from 1.4.4 or newer. From older versions, please restart WoW once.

---

Heiltränke und manche Zauber lassen deinen Nahkampfschwung von vorn beginnen. Das weiß HIVE Combat jetzt auch.

- **Was falsch war:** Nach einem Heiltrank, Buße, Springflut, Totemischem Ruf und ein paar anderen hat das Addon den alten Schwung weitergezählt. Bis zu deinem nächsten Treffer lag es dann um bis zu einen ganzen Schwung daneben.
- **Vergelter:** Passt Richturteil danach noch dazwischen, zeigt die Kachel jetzt **JUDGE**, statt dich zu früh zum **TWIST** zu schicken.
- **Verstärker:** Sekunden und Balken deiner Zweihandwaffe beginnen mit dem Zauber neu.
- **Überlebens-Jäger:** Beim Weaving wartet **HIT** für Raptorstoß auf den Schwung, der wirklich als Nächstes kommt. Mit zwei Waffen zählt nur die Haupthand, denn Raptorstoß geht mit ihr raus.
- **Trinket-Menü aufgeräumt:** Links Tasten und Reiten, rechts Aussehen und Auswahl, darunter das automatische Wechseln. Du scrollst weniger, und die **Schnell-Tasten** haben eine eigene Zeile.
- **Von 1.4.4 oder neuer aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.5.0

Every spec gets its own trinkets, and HIVE Combat is now open source.

- **Trinket Menu per spec:** Swap lists, saved pairs, favorites and hidden trinkets now belong to your spec and switch with it. The menu already said so, but until now all your specs shared one set. Each spec starts with a copy of what you had, so nothing is lost.
- **Set up any spec:** Under **Trinket Menu → Automatic Swaps** you pick the spec you want to edit, also one you're not playing right now. **Copy from** takes over everything from another spec.
- **After a spec switch** the automatic swap waits three seconds until your new spec is settled. Trinkets you picked yourself still go on right away.
- **The same for all specs:** keys, look, position and the mount trinket.
- **Open source:** The code is on [GitHub](https://github.com/hive-guild/hive-combat). WowUp can install it from there, too.
- **A quick `/reload` is enough** if you're coming from 1.4.4 or newer. From older versions, please restart WoW once.

---

Jeder Spec bekommt seine eigenen Trinkets, und HIVE Combat ist jetzt Open Source.

- **Trinket-Menü pro Spec:** Wechsellisten, gespeicherte Paare, Favoriten und Ausgeblendetes gehören jetzt zu deinem Spec und wechseln mit. Im Menü stand das schon, aber bisher haben sich alle deine Specs einen Satz geteilt. Jeder Spec startet mit einer Kopie von dem, was du hattest, es geht also nichts verloren.
- **Jeden Spec einrichten:** Unter **Trinket-Menü → Automatisch wechseln** wählst du, welchen Spec du bearbeitest, auch einen, den du gerade nicht spielst. **Kopieren von** übernimmt alles von einem anderen Spec.
- **Nach einem Specwechsel** wartet die Automatik drei Sekunden, bis dein neuer Spec feststeht. Was du selbst anklickst, wird weiter sofort angelegt.
- **Für alle Specs gleich:** Tasten, Aussehen, Position und das Reit-Trinket.
- **Open Source:** Der Code liegt auf [GitHub](https://github.com/hive-guild/hive-combat). Auch WowUp kann das Addon von dort installieren.
- **Von 1.4.4 oder neuer aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.4.5

Tooltips and trinkets, both a good bit calmer, and a weave tile that knows your build.

- **WoW's own tooltips:** Hover a trinket or something on your consumable bar and you get the normal item tooltip, with one or two lines from HIVE under it. The big card with its badges and key list is gone. What you're wearing no longer pops up beside it, unless you hold **Shift**.
- **Calmer Trinket Menu:** The boxes on your trinkets are gone, and the gold frame is now a choice. The time stands big on the icon, green while the buff runs, and the key sits in the corner like on your action bars. **Ctrl+D** now reads `C-D`, because `CD` looked like a cooldown. On cooldown the icon stays brighter, so you still see which trinket you're wearing. New installs also get a dark plate behind both. If you already use the menu, you find it under **Background**, and **Mark Ready Trinkets** takes the gold frame off.
- **Survival Hunter:** The weave tile now goes by your talents. With **Strider Kick** you get the melee rotation, without it the normal weave, so you can switch between two Survival builds without touching the menu. **Weave Style** is set to **Auto** for everybody once; pick **Normal** or **Melee** if you want it fixed. **Max** is gone.
- **A waiting trinket swap keeps trying:** Sometimes the next trinket was marked but never went on. The menu now tries again on its own, also after the game has turned a swap down or a loot window got in the way. Trinkets you're too low for are skipped.

---

Tooltips und Trinkets, beides ein gutes Stück ruhiger, und eine Weave-Kachel, die deine Skillung kennt.

- **Die normalen WoW-Tooltips:** Fährst du über ein Trinket oder etwas auf deiner Verbrauchsleiste, siehst du den gewohnten Item-Tooltip mit ein, zwei Zeilen von HIVE darunter. Die große Karte mit Schildchen und Tastenliste ist weg. Deine angelegte Ausrüstung klappt daneben nicht mehr auf, außer du hältst **Shift**.
- **Ruhigeres Trinket-Menü:** Die Kästen auf deinen Trinkets sind weg, und den Goldrahmen gibt es nur noch, wenn du ihn willst. Die Zeit steht groß auf dem Symbol, grün, solange der Buff läuft, und die Taste sitzt in der Ecke wie auf deinen Aktionsleisten. **Strg+D** heißt jetzt `C-D`, denn `CD` sah nach Abklingzeit aus. Klingt ein Trinket ab, bleibt das Symbol heller, du siehst also weiter, welches du trägst. Bei Neuinstallationen liegt eine dunkle Platte dahinter. Nutzt du das Menü schon, schaltest du sie bei **Hintergrund** ein, und mit **Bereite Trinkets markieren** nimmst du den Goldrahmen weg.
- **Überlebens-Jäger:** Die Weave-Kachel richtet sich jetzt nach deinen Talenten. Mit **Strider Kick** bekommst du die Nahkampf-Rotation, ohne den normalen Weave. Du wechselst also zwischen zwei Überlebens-Skillungen, ohne ins Menü zu müssen. Der **Weave-Modus** steht einmalig bei allen auf **Auto**, mit **Normal** oder **Nahkampf** legst du ihn fest. **Max** gibt es nicht mehr.
- **Ein vorgemerkter Trinket-Wechsel bleibt dran:** Manchmal war das nächste Trinket vorgemerkt, wurde aber nie angelegt. Das Menü versucht es jetzt von selbst weiter, auch wenn das Spiel einen Wechsel abgelehnt hat oder ein Beutefenster dazwischenkam. Trinkets, für die deine Stufe nicht reicht, überspringt es.

## 1.4.4

The seal bar is back, and the menu is easier to read.

- **Retribution Paladin:** You can put your active seal back on top of the Twist tile, as a slim bar with icon, seconds and a line that runs down. 1.4.0 took it away without a word, and it was missed. Pick **Caption** under **Layout → Tile Look → Seal Display**. If 1.4.0 switched yours to **Label**, please pick it once more. If you never changed anything, nothing changes.
- **Sharper menu text:** WoW moves small letters to whole pixels, which left little gaps inside words. The menu font is now made for that, so words hold together and the letters are a touch stronger.
- **Restart WoW once** to see the new menu font. Everything else works after a `/reload`.

---

Die Siegel-Leiste ist wieder da, und das Menü liest sich besser.

- **Vergelter-Paladin:** Dein aktives Siegel kann wieder oben auf der Twist-Kachel stehen, als schmale Leiste mit Symbol, Sekunden und einer Linie, die abläuft. Mit 1.4.0 war sie ohne ein Wort verschwunden, und sie hat gefehlt. Du findest sie unter **Layout → Kachel-Optik → Siegel-Anzeige** als **Kopfzeile**. Hat 1.4.0 deine auf **Schild** umgestellt, wähl sie bitte einmal neu aus. Hast du nie etwas geändert, bleibt alles, wie es ist.
- **Schärfere Schrift im Menü:** WoW schiebt kleine Buchstaben auf ganze Pixel, dadurch entstanden kleine Lücken mitten im Wort. Die Menüschrift ist jetzt genau dafür gebaut: Wörter halten zusammen, und die Buchstaben sind etwas kräftiger.
- **Starte WoW einmal neu**, dann siehst du die neue Menüschrift. Alles andere geht mit einem `/reload`.

## 1.4.3

Small cards that stay with their enemy, and an Auto-Queue that keeps its cool on loading screens.

- **Procs on other enemies:** The small cards now sit right next to the nameplate they belong to. They're slimmer, with a line in the proc's color on the side facing the enemy, so you can tell in a pack who got hit.
- **Execute, Hammer of Wrath and Shadow Word: Death:** On enemies you're not targeting, the icon moves to the other side of the nameplate when it would be in the way of the cards. On your target it stays where it was.
- **Trinket Menu:** After a loading screen, Auto-Queue could put on a trinket that still had minutes of cooldown left. Now it waits a few seconds and remembers how long each cooldown really has to go. And if a trinket is locked for a moment, it tries again.
- **Undermine Real:** The coin reminder now sits exactly in the middle of its spot. Until now it hung a little to the left, even at X 0.
- **Gnomish Battle Chicken:** The 90-second countdown is gone. What you see is the buff that matters, Battle Squawk. Auto-Queue still leaves the trinket on until the buff has run out, or until the chicken is gone without a squawk.
- **A quick `/reload` is enough** if you're coming from 1.4.0 or newer. From older versions, please restart WoW once.

---

Kleine Karten, die bei ihrem Gegner bleiben, und eine Automatik, die am Ladebildschirm die Nerven behält.

- **Procs an anderen Gegnern:** Die kleinen Karten sitzen jetzt direkt an der Namensplakette, zu der sie gehören. Sie sind flacher und haben zum Gegner hin eine Linie in der Farbe des Procs. So siehst du auch im Pulk, wen es erwischt hat.
- **Hinrichten, Hammer des Zorns und Schattenwort: Tod:** Bei Gegnern, die du nicht im Ziel hast, rückt das Symbol auf die andere Seite der Plakette, wenn es den Karten sonst im Weg wäre. An deinem Ziel bleibt es, wo es war.
- **Trinket-Menü:** Nach einem Ladebildschirm konnte die Automatik ein Trinket anlegen, das noch minutenlang Abklingzeit hatte. Jetzt wartet sie ein paar Sekunden und merkt sich, wie lange jede Abklingzeit wirklich noch läuft. Und ist ein Trinket gerade gesperrt, versucht sie es später noch mal.
- **Undermine Real:** Die Münz-Erinnerung sitzt jetzt genau in der Mitte ihres Platzes. Bisher hing sie etwas zu weit links, auch bei X 0.
- **Gnomisches Kampfhuhn:** Der Countdown über 90 Sekunden ist weg. Du siehst den Buff, auf den es ankommt: Battle Squawk. Die Automatik lässt das Trinket trotzdem an, bis der Buff ausgelaufen ist oder das Huhn ohne Gegacker verschwindet.
- **Von 1.4.0 oder neuer aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.4.2

A small one, mostly for hunters.

- **Marksmanship, before the pull:** Pre-Cast now counts down to Sniper Shot instead of Aimed Shot. It takes 4 seconds to cast, so you start a good bit earlier.
- **Marksmanship, in the fight:** `SNIPER` no longer lights up gold when your target is too close or too far away for it. And when Arcane Shot and Aimed Shot are both ready, you now see `ARCANE` first, because it's instant.
- **Survival:** If you've set the Weave tile to stay in melee, Pre-Cast no longer asks for Aimed Shot. If you play Survival purely at range, HIVE Combat no longer takes you for a melee.
- **Arcane Mage:** `TOO LATE` stays visible, even when you're low on mana or saving it. Until now `CONSERVE` could cover it.
- **Retribution Paladin:** Switch **Judge First** on or off while the Twist preview is running and it no longer gets mixed up.
- **A quick `/reload` is enough** if you're coming from 1.4.0 or 1.4.1. From older versions, please restart WoW once.

---

Ein kleines Update, vor allem für Jäger.

- **Treffsicherheit, vor dem Pull:** Pre-Cast zählt jetzt auf den Scharfschützenschuss runter statt auf den Gezielten Schuss. Der braucht 4 Sekunden, du fängst also ein gutes Stück früher an.
- **Treffsicherheit, im Kampf:** `SNIPER` leuchtet nicht mehr golden, wenn dein Ziel dafür zu nah oder zu weit weg ist. Und sind Arkaner Schuss und Gezielter Schuss beide bereit, siehst du jetzt zuerst `ARCANE`, weil der sofort rausgeht.
- **Überleben:** Hast du die Weave-Kachel auf Nahkampf gestellt, will Pre-Cast keinen Gezielten Schuss mehr von dir. Und spielst du Überleben nur aus der Ferne, hält dich HIVE Combat nicht mehr für einen Nahkämpfer.
- **Arkan-Magier:** `TOO LATE` bleibt jetzt stehen, auch wenn dein Mana knapp ist oder du es sparst. Bisher konnte `CONSERVE` es verdecken.
- **Vergelter-Paladin:** Schaltest du **Richturteil zuerst** um, während die Twist-Vorschau läuft, kommt sie nicht mehr durcheinander.
- **Von 1.4.0 oder 1.4.1 aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.4.1

This one is all about performance. HIVE Combat looks and works exactly like it did in 1.4.0, it just asks a lot less of your computer.

- **Much less work in a fight:** In my recorded sessions, HIVE Combat needs about 44% less CPU time than 1.4.0. In simulated fights for all nine classes it's about 41% less. The savings come from reading the combat log as well as from the class displays and warnings.
- **Lighter at login:** Icons on nameplates and helper windows are now only created when you actually need them. That's about 72% fewer interface elements when the game loads, and tanks save a good 5 MB of memory.
- **Easier on 40-player raids:** In a full raid, HIVE Combat leaves only a little over half as much memory for the game to clean up while you play.
- **Smoother sliders:** Dragging a slider in the `/hc` menu feels noticeably calmer now.
- **What the numbers mean:** They only cover HIVE Combat's own share, measured in recordings and simulations. How many FPS you get out of it in a raid depends on your computer and your other addons, so I can't promise a number.
- **A quick `/reload` is enough** if you're coming from 1.4.0. From older versions, please restart WoW once.

---

Diesmal geht es nur um Leistung. HIVE Combat sieht aus wie in 1.4.0 und funktioniert auch genauso, verlangt deinem Rechner aber deutlich weniger ab.

- **Viel weniger Arbeit im Kampf:** In meinen aufgezeichneten Sessions braucht HIVE Combat rund 44 % weniger CPU-Zeit als 1.4.0. In simulierten Kämpfen mit allen neun Klassen sind es rund 41 % weniger. Gespart wird beim Lesen des Kampflogs genauso wie bei den Klassenanzeigen und Warnungen.
- **Sparsamer beim Einloggen:** Symbole an Namensplaketten und Hilfsfenster entstehen jetzt erst, wenn du sie wirklich brauchst. Das sind rund 72 % weniger Oberflächen-Elemente beim Laden, und Tanks sparen gut 5 MB Speicher.
- **Entspannter im 40-Mann-Raid:** Im vollen Raid hinterlässt HIVE Combat nur noch gut halb so viel Speicher, den das Spiel nebenbei aufräumen muss.
- **Ruhigere Regler:** Ziehst du im `/hc`-Menü an einem Regler, läuft das jetzt spürbar ruhiger.
- **Was die Zahlen bedeuten:** Sie gelten nur für den Anteil von HIVE Combat, gemessen in Aufzeichnungen und Simulationen. Wie viele FPS dir das im Raid bringt, hängt von deinem Rechner und deinen anderen Addons ab, eine feste Zahl kann ich dir also nicht versprechen.
- **Von 1.4.0 aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.4.0

HIVE Combat explained itself too much. The menu, the texts and the displays in a fight all got a good clear-out. There's a new logo too: the HIVE horse now carries a sword.

- **New menu:** It now looks like HIVE Guild Tools. Every module is on the left with its own icon, and its settings are one click away. The preview is always there, so you see what you change.
- **Way fewer words:** Shorter names, short tooltips, and no more lines that just repeat the label.
- **Calmer in a fight:** `WRATH` instead of `WRATH!`, flat colors, and just the four corners around what you should press. The colored edge on the left is only for warnings now, so you notice it again.
- **Nothing overlaps at other enemies:** The small proc cards now leave room for the execute icon, just like they do for the tank icons.
- **More for the Gnomish Battle Chicken:** Use it and an icon counts down its 90 seconds. When it squawks, Battle Squawk (5% attack speed) gets its own icon with the time left. The game doesn't tell addons if the chicken dies early, so the 90 seconds are the most it can last. Both sit with **Procs & Potions**.
- **Clearer words:** `FB -> PYRO` is now `FIRE BLAST`, `AB!` is `ARCANE BLAST`, `CL!` is `CHAIN`, `FAST HL!` is `HOLY LIGHT`. Twist into Seal of Fury by accident and it says `SEAL OF FURY`.
- **Fewer looks to pick from:** The Twist tile keeps Row, Card and Compact. The highlight keeps corners, proc glow and thin rim, in gold or white. If you used one of the others, you get the closest one and your tile stays where it was.
- **Short intro:** Welcome, combat log, done.
- **"Warnings only"** moved to the Warnings page.
- **Please restart WoW once** after this update. A `/reload` isn't enough, because there are new fonts and a new logo.

---

HIVE Combat hat zu viel erklärt. Menü, Texte und die Anzeigen im Kampf sind jetzt ordentlich entrümpelt. Ein neues Logo gibt es auch: Das HIVE-Pferd trägt jetzt ein Schwert.

- **Neues Menü:** Es sieht jetzt aus wie HIVE Guild Tools. Links stehen alle Module mit eigenem Symbol, ein Klick und du bist bei den Einstellungen. Die Vorschau ist immer da, du siehst also gleich, was du änderst.
- **Viel weniger Text:** Kürzere Namen, kurze Tooltips und keine Zeilen mehr, die nur den Namen wiederholen.
- **Ruhiger im Kampf:** `WRATH` statt `WRATH!`, glatte Farben und nur noch vier Ecken um das, was du drücken sollst. Den farbigen Rand links haben jetzt nur noch Warnungen, damit er wieder auffällt.
- **An anderen Gegnern überlappt nichts mehr:** Die kleinen Proc-Karten lassen dem Hinrichten-Symbol jetzt Platz, genau wie den Tank-Symbolen.
- **Mehr fürs Gnomische Kampfhuhn:** Benutzt du es, zählt ein Symbol seine 90 Sekunden runter. Gackert es, bekommt Battle Squawk (5 % Angriffstempo) ein eigenes Symbol mit Restzeit. Ob das Huhn früher stirbt, verrät das Spiel Addons nicht, die 90 Sekunden sind also das Maximum. Beides findest du bei **Procs & Tränke**.
- **Klarere Wörter:** `FB -> PYRO` heißt jetzt `FIRE BLAST`, `AB!` ist `ARCANE BLAST`, `CL!` ist `CHAIN` und `FAST HL!` ist `HOLY LIGHT`. Twistest du aus Versehen in Seal of Fury, steht da `SEAL OF FURY`.
- **Weniger Stile zur Auswahl:** Bei der Twist-Kachel bleiben Zeile, Karte und Kompakt. Bei der Hervorhebung bleiben Ecken, Proc-Glow und dünner Rand, in Gold oder Weiß. Hattest du etwas anderes, bekommst du den ähnlichsten Stil, und deine Kachel bleibt an ihrem Platz.
- **Kurzes Intro:** Willkommen, Kampflog, fertig.
- **„Nur Warnungen“** findest du jetzt auf der Seite Warnungen.
- **Bitte starte WoW nach dem Update einmal neu.** Ein `/reload` reicht nicht, weil neue Schriften und ein neues Logo dabei sind.

## 1.3.4

This one keeps your Battle Chicken alive. It's for everyone who lets the Trinket Menu swap trinkets automatically.

- **Your Battle Chicken gets to finish its fight:** In WoW Forever, taking off the trinket also takes away the chicken and Battle Squawk. Automatic swaps now wait until its 90 seconds are up and the buff is gone.
- **Same for other helpers:** Dragonlings, Barov Peasant Caller, Goblin Bomb Dispenser, Defender of the Timbermaw and more stay on while their helper is out.
- **Buffs that come in two parts count too:** With Diamond Flask, for example, the swap also waits for the Strength buff after the heal.
- **You can see it:** The dock now shows how long your helper can stay (even if it dies early), and the tooltip tells you when automatic swaps are waiting.
- **Your mount trinket waits as well:** If you mount up while your trinket is still working, the Carrot goes on afterwards.
- **Your own clicks still win:** If you pick a trinket yourself, it swaps right away, or right after the fight.
- **25 more trinkets are known,** including the engineering ones. If HIVE Combat doesn't know a trinket yet, automatic swaps leave it on for 90 seconds after you use it, to be safe.
- **A quick `/reload` is enough** if you're coming from 1.3.3. From older versions, please restart WoW once.

---

Dieses Update rettet dein Kampfhuhn. Es ist für alle, die ihre Trinkets vom Trinket-Menü automatisch wechseln lassen.

- **Dein Kampfhuhn darf zu Ende kämpfen:** Legst du in WoW Forever das Trinket ab, sind auch das Huhn und sein Buff (Battle Squawk) weg. Die Automatik wartet jetzt, bis seine 90 Sekunden um sind und der Buff weg ist.
- **Gilt auch für andere Helfer:** Drachlinge, Barov Peasant Caller, Goblin Bomb Dispenser, Defender of the Timbermaw und weitere bleiben angelegt, solange ihr Helfer da ist.
- **Zweiteilige Buffs zählen mit:** Beim Diamond Flask wartet der Wechsel zum Beispiel auch den Stärke-Buff nach der Heilung ab.
- **Du siehst es auch:** Im Dock steht jetzt, wie lange dein Helfer noch bleiben kann (auch wenn er früher stirbt), und der Tooltip sagt dir, wenn die Automatik gerade wartet.
- **Dein Reit-Trinket wartet mit:** Sitzt du auf, während dein Trinket noch wirkt, kommt die Karotte erst danach.
- **Deine Klicks gehen weiter vor:** Wählst du selbst ein Trinket, wechselt es sofort oder direkt nach dem Kampf.
- **25 weitere Trinkets sind bekannt,** auch die aus der Ingenieurskunst. Kennt HIVE Combat ein Trinket noch nicht, lässt die Automatik es nach dem Benutzen sicherheitshalber 90 Sekunden an.
- **Von 1.3.3 aus reicht ein kurzes `/reload`.** Kommst du von einer älteren Version, starte WoW bitte einmal neu.

## 1.3.3

A small one for Retribution Paladins who twist seals with Unsealed Wrath.

- **Judgement before the switch:** When it's time to leave Seal of Command and Judgement is ready, the Twist tile now says `JUDGE` first. Judge, then `TWIST` tells you to switch. That way your Judgement still goes out with Seal of Command.
- **Gray `JUDGE` means don't switch yet:** Judgement is ready in a moment, so keep Seal of Command up. When `JUDGE` turns gold, press it. If Judgement takes longer, you get `TWIST` right away, just like before.
- **See it before you fight:** Preview in `/hc` shows all steps in order, and the Retribution page and class guide explain the colors.
- **It knows when to stay quiet:** You never see `JUDGE` under Seal of Fury, because that Judgement would taunt. It also stays away when you have no target, stand too far away or are out of mana.
- **Works in every tile look and is on by default.** If you don't want it, switch off "Judgement before the switch" on the Retribution page in `/hc`.
- **Please restart WoW once** after this update. A `/reload` isn't enough this time, because there's a new file.

---

Ein kleines Update für Vergelter, die mit Unsealed Wrath ihre Siegel twisten.

- **Richturteil vor dem Wechsel:** Ist es Zeit, Siegel des Befehls zu verlassen, und Richturteil ist bereit, steht auf der Twist-Kachel jetzt zuerst `JUDGE`. Erst richten, dann sagt dir `TWIST`, dass du wechseln kannst. So geht dein Richturteil noch mit Siegel des Befehls raus.
- **Graues `JUDGE` heißt noch nicht wechseln:** Richturteil ist gleich bereit, also behalt Siegel des Befehls. Wird `JUDGE` golden, drück drauf. Dauert es länger, kommt wie bisher direkt `TWIST`.
- **Schau's dir vor dem Kampf an:** Die Vorschau in `/hc` zeigt alle Schritte nacheinander, und die Vergelter-Seite und der Klassenguide erklären die Farben.
- **Es hält sich zurück, wenn es nicht passt:** Unter Seal of Fury siehst du nie `JUDGE`, denn dieses Richturteil würde spotten. Auch ohne Ziel, außer Reichweite oder ohne Mana bleibt es weg.
- **Läuft in jedem Kachel-Stil und ist von Anfang an aktiv.** Wenn du es nicht magst, schalte in `/hc` auf der Vergelter-Seite „Richturteil vor dem Wechsel“ aus.
- **Bitte starte WoW nach dem Update einmal neu.** Ein `/reload` reicht diesmal nicht, weil eine neue Datei dabei ist.

## 1.3.2

This one is all about the optional Trinket Menu. It's easier to read, the timers are more reliable, and the flyout no longer switches slots on you by accident.

- **Easier to read at a glance:** Running timers now sit on a soft fade at the top of the slot instead of a hard bar. The frame is slimmer, and active buffs get a thin progress bar.
- **Nothing overlaps anymore:** The corner brackets moved to the top, away from your hotkey and queue markers. The markers also move up on their own while a progress bar is running.
- **You always see which slot you're picking for:** While the flyout is open, a small line marks the active dock slot.
- **Tidier flyout:** Switch slots directly with `[1]` and `[2]`. List view shows names in their quality colors, usable trinkets get a golden dot when they're ready, and favorites have a bar on the left.
- **Swap both trinkets with one click:** The new `1<>2` button in the flyout swaps them right away out of combat. In combat, the swap is queued until the fight is over.
- **The flyout stays on your slot:** In click mode (the default), it no longer jumps when your mouse brushes the other slot. Right-click the other slot to switch, or the same one to close it.
- **Opens where there's room:** Depending on where your dock sits, the flyout now opens up, down, left or right, so it also fits beside a vertical dock.
- **Auto-Queue is easier to set up:** In `/hc` under Trinket Menu, you now get clean arrow and remove buttons for up to 12 entries. A new bar shows up to 12 trinkets from your bags, and one click adds them.
- **More reliable timers:** Shared cooldowns between your two trinkets are now recognized no matter which one you use first. After a `/reload`, the 30-second equip lockout also shows for trinkets HIVE Combat doesn't know yet.
- **Buffs you click off are gone:** Out of combat, their timer no longer keeps running. When HIVE Combat learns a new trinket out of combat, it now looks for that trinket's own spell first.
- **New compact tooltips** for the dock, flyout and presets, in the same look as the rest of the addon. Presets show the names of the trinkets you saved. Hold Shift to see the full WoW item tooltip.
- **Coming from 1.3.0 or 1.3.1,** a quick `/reload` is all you need. From older versions, please restart WoW once.

---

Diesmal dreht sich alles um das optionale Trinket-Menü. Es ist besser lesbar, die Timer sind zuverlässiger, und das Flyout wechselt dir nicht mehr aus Versehen den Platz.

- **Auf einen Blick lesbar:** Laufende Timer stehen jetzt oben im Slot auf einem weichen Verlauf statt auf einem harten Balken. Der Rahmen ist schlanker, und aktive Buffs bekommen einen feinen Fortschrittsbalken.
- **Nichts überlappt mehr:** Die Eck-Klammern sitzen jetzt oben und kommen Hotkey- und Queue-Marken nicht mehr in die Quere. Läuft ein Fortschrittsbalken, rücken die Marken von selbst ein Stück hoch.
- **Du siehst immer, für welchen Platz du auswählst:** Solange das Flyout offen ist, markiert ein kleiner Strich den aktiven Dock-Slot.
- **Aufgeräumtes Flyout:** Mit `[1]` und `[2]` wechselst du direkt den Platz. In der Listenansicht haben die Namen ihre Qualitätsfarbe, benutzbare Trinkets zeigen einen goldenen Punkt, wenn sie bereit sind, und Favoriten haben links einen Balken.
- **Beide Trinkets mit einem Klick tauschen:** Der neue Knopf `1<>2` im Flyout tauscht sie außerhalb des Kampfs sofort. Im Kampf wird der Tausch vorgemerkt, bis der Kampf vorbei ist.
- **Das Flyout bleibt bei deinem Platz:** Im Klick-Modus (Standard) springt es nicht mehr um, wenn deine Maus den anderen Platz streift. Rechtsklick auf den anderen Platz schaltet um, Rechtsklick auf denselben schließt es.
- **Klappt dahin auf, wo Platz ist:** Je nachdem, wo dein Dock sitzt, öffnet sich das Flyout jetzt nach oben, unten, links oder rechts. So passt es auch neben ein vertikales Dock.
- **Auto-Queue leichter einrichten:** In `/hc` unter Trinket-Menü gibt es jetzt saubere Pfeil- und Entfernen-Knöpfe für bis zu 12 Einträge. Eine neue Leiste zeigt bis zu 12 Trinkets aus deinen Taschen, und ein Klick fügt sie hinzu.
- **Zuverlässigere Timer:** Gemeinsame Abklingzeiten deiner beiden Trinkets werden jetzt erkannt, egal welches du zuerst zündest. Nach einem `/reload` siehst du die 30 Sekunden Anlege-Sperre auch bei Trinkets, die HIVE Combat noch nicht kennt.
- **Weggeklickte Buffs sind wirklich weg:** Außerhalb des Kampfs läuft ihr Timer nicht mehr weiter. Lernt HIVE Combat außerhalb des Kampfs ein neues Trinket, sucht es jetzt zuerst nach dessen eigenem Zauber.
- **Neue kompakte Tooltips** für Dock, Flyout und Presets, im selben Look wie der Rest des Addons. Bei Presets stehen die Namen der gespeicherten Trinkets dabei. Mit Shift siehst du den vollen Item-Tooltip von WoW.
- **Von 1.3.0 oder 1.3.1** reicht ein kurzes `/reload`. Von älteren Versionen bitte WoW einmal neu starten.

## 1.3.1

I compared the advice for all nine classes with the current level 60 raid rotations. In a few places HIVE Combat told you to press the wrong thing. That's fixed.

- **Arcane Mage:** `CONSERVE` no longer gets in the way while you're still building Arcane Blast stacks at low mana, so `WRATH!` actually shows up. Pure Arcane now sees `WRATH!` whenever Arcane Wrath is ready, Arcane-Fire still waits for 4 stacks. With Presence of Mind up, it's always `WRATH!`. If you prefer a fixed stack count, pick it again under Arcane.
- **Fire Mage:** Deep Fire gets a new `AB!` on the Fire tile when your Arcane Blast buff is about to run out. Frostfire builds without Ice Barrier no longer get the Frost tile, because Ice Lance only gets in their way. You can still switch it on.
- **Frost Mage:** Cold Snap lights up only in the first 3 seconds after a Cone of Cold, when it's worth it. And Ice Lance hits frozen targets for `x4`, not `x3`.
- **Holy Paladin:** `VIGIL SHOCK!` turns gold only when Holy Shock is ready and you have the mana. Until then the window counts down quietly with the cooldown on top. Without Light's Vigil you now see when Holy Shock is ready.
- **Fury Warrior:** In Berserker Stance, Spearing Strike waits until Bloodthirst and Whirlwind are both on cooldown.
- **Marksmanship Hunter:** `SNIPER!` lets Aimed Shot and Arcane Shot go first.
- **Survival Hunter:** The ranged build no longer gets the melee weave tile.
- **Subtlety Rogue:** Ghostly Strike now says `GARROTE!`. Death Mark builds without 3 points in Improved Slice and Dice no longer see `NO SLICE`.
- **Enhancement Shaman:** At 5 Maelstrom stacks a ready Stormstrike comes first, so your Lightning Bolt gets the 20% bonus. In AoE mode, `BOLT!` comes last.
- **Clearer tooltips** for Riptide (`CH +50%` counts only for Chain Heals cast on that target), Barkskin (physical damage only), Spearing Strike, Soul Fire, Sniper Shot and the Death Mark card, which doesn't work with Deadly Poison.
- **Consumables:** Elixirs now count as one hour long, and the Scroll of Cat Familiar is in the list.
- **Coming from 1.3.0,** a quick `/reload` is all you need. From older versions, please restart WoW once.

---

Ich habe die Hinweise aller neun Klassen mit den aktuellen Raid-Rotationen auf Stufe 60 verglichen. An ein paar Stellen hat dir HIVE Combat das Falsche geraten. Das ist jetzt behoben.

- **Arkan-Magier:** `CONSERVE` funkt nicht mehr dazwischen, wenn du bei wenig Mana noch Arkanschlag-Stapel aufbaust. So kommt `WRATH!` auch wirklich. Reines Arkan sieht `WRATH!` jetzt, sobald Arkaner Zorn bereit ist, Arkan-Feuer wartet weiter auf 4 Stapel. Mit Geistesgegenwart heißt es immer `WRATH!`. Willst du lieber eine feste Stapelzahl, stell sie bei Arkan einfach wieder ein.
- **Feuer-Magier:** Deep Fire bekommt auf der Feuer-Kachel ein neues `AB!`, wenn dein Arkanschlag-Buff ausläuft. Frostfeuer ohne Eisbarriere bekommt keine Frost-Kachel mehr, weil Eislanze dort nur stört. Einschalten kannst du sie weiterhin.
- **Frost-Magier:** Kälteeinbruch leuchtet nur noch in den ersten 3 Sekunden nach einem Kältekegel, wenn er sich lohnt. Und Eislanze trifft gefrorene Ziele mit `x4`, nicht `x3`.
- **Heilig-Paladin:** `VIGIL SHOCK!` wird erst golden, wenn Heiliger Schock bereit ist und dein Mana reicht. Bis dahin zählt das Fenster ruhig herunter, mit der Abklingzeit darüber. Ohne Wacht des Lichts siehst du jetzt, wann Heiliger Schock bereit ist.
- **Furor-Krieger:** In Berserkerhaltung wartet Spearing Strike, bis Blutdurst und Wirbelwind beide abklingen.
- **Treffsicherheits-Jäger:** `SNIPER!` lässt Gezieltem und Arkanem Schuss den Vortritt.
- **Überlebens-Jäger:** Der Fernkampf-Build bekommt keine Weave-Kachel für den Nahkampf mehr.
- **Täuschungs-Schurke:** Bei Geisterhafter Stoß steht jetzt `GARROTE!`. Death-Mark-Builds ohne 3 Punkte in Verbessertes Zerhäckseln sehen kein `NO SLICE` mehr.
- **Verstärker-Schamane:** Bei 5 Mahlstrom-Stapeln kommt ein bereiter Sturmschlag zuerst, damit dein Blitzschlag die 20 % Bonus mitnimmt. Im Flächenmodus kommt `BOLT!` zuletzt.
- **Klarere Tooltips** bei Springflut (`CH +50%` gilt nur für Kettenheilung direkt auf dieses Ziel), Baumrinde (nur körperlicher Schaden), Spearing Strike, Seelenfeuer, Scharfschützenschuss und der Death-Mark-Karte, die mit Tödlichem Gift nicht funktioniert.
- **Verbrauchsgüter:** Elixiere zählen jetzt eine Stunde, und die Scroll of Cat Familiar steht in der Liste.
- **Von 1.3.0** reicht ein kurzes `/reload`. Von älteren Versionen bitte WoW einmal neu starten.

## 1.3.0

- **Far fewer missing seal and Windfury cards.** The game now often names a hit a few milliseconds before it lands, and HIVE Combat stayed quiet too often because of that. It now looks at everything that happened around a swing and works out which hit was which, even with Consecration ticks, trinkets and other procs in the same moment.
- **Killing blows show up.** When a big seal twist, a seal proc or Windfury finishes the target, the card now almost always appears, and right away. If it's unclear how many seal copies were in there, you see the amounts without a count.
- **Better Windfury Totem cards for warriors, rogues, hunters, druids and shamans,** also next to Whirlwind, Cleave and bleeds.
- **Overpower outside Battle Stance.** The Arms tile now shows Overpower and Spearing Strike in Berserker Stance too, whenever switching is worth it. The nameplate icon also reacts to dodged white swings in raids. With many melees on one target it only lights up when the dodge was clearly yours, so some stay silent. It works while leveling now as well.
- **NO REND stays quiet** on enemies that can't bleed.
- **Mini-cards on other nameplates** sit closer to the plate, have room for four digits and move aside when another icon appears. In groups, cards no longer get lost when the game names the proc after the hit. Heart of Wyrmthalak and Shadow Oil are recognized reliably.
- **Trinket Menu:** new installs start with the dock in a free spot instead of on top of tank cooldowns or shaman reminders. If yours overlaps, just unlock and move it.
- **Easier to find your way around.** The item proc example shows the main card and the mini-cards, the intro mentions the optional modules, modules have the same name everywhere, and the Trinket Menu page is written in plain words.
- **Please restart WoW once after updating.** This version adds new files, a `/reload` isn't enough.

---

- **Deutlich weniger verschluckte Siegel- und Windfury-Karten.** Das Spiel nennt einen Treffer inzwischen oft ein paar Millisekunden, bevor er ankommt. HIVE Combat blieb deshalb zu oft still. Jetzt schaut es sich alles rund um einen Schlag an und findet heraus, welcher Treffer was war, auch wenn Weihe-Ticks, Trinkets und andere Procs gleichzeitig kommen.
- **Todesschläge werden angezeigt.** Wenn ein großer Seal Twist, ein Siegel-Proc oder Windfury das Ziel umhaut, kommt die Karte jetzt fast immer, und zwar sofort. Ist unklar, wie viele Siegel-Kopien dabei waren, siehst du die Beträge ohne Zähler.
- **Bessere Karten für das Totem des Windzorns** bei Kriegern, Schurken, Jägern, Druiden und Schamanen, auch neben Wirbelwind, Spalten und Blutungen.
- **Überwältigen außerhalb der Kampfhaltung.** Die Waffen-Kachel zeigt Überwältigen und Spearing Strike jetzt auch in Berserkerhaltung, wenn sich der Wechsel lohnt. Das Symbol an der Namensplakette reagiert auch im Raid auf ausgewichene weiße Schläge. Bei vielen Nahkämpfern am selben Ziel leuchtet es nur, wenn das Ausweichen eindeutig dir galt, manche bleiben also stumm. Beim Leveln funktioniert es jetzt ebenfalls.
- **NO REND bleibt still,** wenn ein Gegner nicht bluten kann.
- **Mini-Karten an anderen Namensplaketten** sitzen näher an der Plakette, haben Platz für vierstellige Beträge und rücken zur Seite, wenn ein weiteres Symbol dazukommt. In Gruppen gehen keine Karten mehr verloren, wenn das Spiel den Proc erst nach dem Treffer nennt. Heart of Wyrmthalak und Schattenöl werden zuverlässig erkannt.
- **Trinket-Menü:** Bei neuen Installationen startet das Dock an einem freien Platz statt auf Tank-Cooldowns oder Schamanen-Hinweisen. Überlappt es bei dir, einfach entsperren und verschieben.
- **Leichter zurechtfinden.** Das Beispiel für Item-Procs zeigt jetzt Haupt- und Mini-Karten, das Intro nennt die optionalen Module, jedes Modul heißt überall gleich, und die Trinket-Seite kommt ohne Fachchinesisch aus.
- **Bitte WoW nach dem Update einmal komplett neu starten.** Es kommen neue Dateien dazu, ein `/reload` reicht nicht.

## 1.2.3

- **AoE & chain damage procs on every hit nameplate.** When weapons or trinkets like **Wyr'raendor, the Rotcleaver**, **Flame Wrath**, **Thunderfury**, **Buriza-Do Kyanon**, **Satchel of Iron/Dark Iron Bombs**, or **Secare'alas** cleave across a pack, your main target keeps the full proc card while every other hit visible nameplate gets a compact mini-card (icon + hit amount, white crit highlight). No extra toggle needed — it runs automatically whenever item damage procs are enabled.
- **Clean opposite-side placement for pack readability.** Compact off-target mini-cards anchor on the opposite side of your main-target card stack and sit one layer beneath it, so they never crowd your main-target Seal, Windfury, or proc cards in tight packs. On tanks and warriors, they automatically step clear of active nameplate signets (`LOOSE`, `Sunder`, `Overpower`) at any card scale.
- **Shadow Oil, Frost Oil & Firestone proc cards.** Temporary weapon damage procs from **Shadow Oil**, **Frost Oil**, and **Firestone** now show up automatically alongside your item damage procs (with built-in Undead *Touch of the Grave* filtering so racial shadow ticks do not trigger false oil cards). Permanent enchants like *Fiery Weapon* and *Lifestealing* stay untouched as conflict guards.
- **After updating from 1.2.0, 1.2.1, or 1.2.2,** a quick `/reload` is all you need. Coming from 1.1.x or older, restart WoW once so the Trinket Menu files load.

---

- **AoE- & Ketten-Schadensprocs auf allen getroffenen Namensplaketten.** Wenn Waffen oder Trinkets wie **Wyr'raendor, the Rotcleaver**, **Flame Wrath**, **Thunderfury**, **Buriza-Do Kyanon**, **Satchel of Iron/Dark Iron Bombs** oder **Secare'alas** in eine Gruppe schlagen, behält dein Hauptziel die volle Proc-Karte und jede weitere getroffene sichtbare Namensplakette zeigt eine kompakte Mini-Karte (Symbol + Betrag, weißer Crit-Fokus). Läuft ohne zusätzlichen Schalter automatisch mit, sobald Item-Schadensprocs aktiv sind.
- **Aufgeräumte Gegenseiten-Platzierung im Pulk.** Kompakte Off-Target-Mini-Karten sitzen gespiegelt auf der Gegenseite deines Hauptziel-Kartenstapels und eine Ebene dahinter, damit sie im Getümmel weder deine Hauptziel-Karten noch Siegel- oder Windfury-Treffer verdecken. Bei Tanks und Kriegern weichen sie aktiven Plaketten-Signets (`LOOSE`, `Sunder`, `Overpower`) in jeder Skalierung automatisch aus.
- **Schattenöl, Frostöl & Feuerstein als Proc-Karten.** Temporäre Waffenprocs durch **Shadow Oil**, **Frost Oil** und **Firestone** erscheinen ab sofort automatisch neben deinen Item-Schadensprocs (inklusive Filter für Untoten-*Touch of the Grave*, damit Volksprocs keine falschen Schattenöl-Karten auslösen). Dauerhafte Verzauberungen wie *Fiery Weapon* und *Lifestealing* bleiben unverändert als Konfliktschutz erhalten.
- **Nach dem Update von 1.2.0, 1.2.1 oder 1.2.2** reicht ein kurzes `/reload`. Kommst du von 1.1.x oder älter, starte WoW einmal komplett neu, damit die Trinket-Menü-Dateien geladen werden.

## 1.2.2

- **Clearer active-use highlight & cooldown readability on the Trinket Menu.** Active on-use trinket buffs no longer get buried under Blizzard's dark cooldown sweep: the icon stays full brightness with a crisp emerald frame, outer edge highlight, top sheen, corner accents and a bright countdown on top. Regular cooldowns and 30-second equip/shared timers now render cleanly above the radial sweep (never sliced half-dark by the swipe edge, with third-party double numbers suppressed) over a subtle dark top band.
- **Smooth countdowns & progress bars.** Replaced the coarse 0.25 s timer refresh with a frame-synced `OnUpdate` driver (hidden with zero overhead while idle) and a native `StatusBar` progress bar so tenths under 10 seconds and active-buff bars drain smoothly without stutter or a `10.0` jump.
- **Cleaner Trinket Menu defaults & reload persistence.** Fresh setups now start without the dock background (`Dock background` off) and open the flyout on **Right-click** (alongside Horizontal, Compact grid, 40 px and all three signal highlights on; existing saved profiles stay untouched). Also fixed `InitDB` so saved Trinket Menu presets, Auto-Queue lists, favorites, hidden trinkets and learned buff durations persist cleanly across `/reload`.
- **After updating from 1.2.0 or 1.2.1,** a quick `/reload` is all you need. Coming from 1.1.x or older, restart WoW once so the new Trinket Menu files load.

---

- **Aktive Trinket-Buffs klar hervorgehoben & Cooldowns sauber lesbar.** Laufende On-Use-Trinkets verschwinden nicht mehr hinter Blizzards dunklem Cooldown-Swipe: Das Symbol bleibt voll hell und hebt sich mit kräftigem smaragdgrünem Rahmen, Außenkante, Top-Sheen, Eckakzenten und gut lesbarem Timer darüber ab. Reguläre Cooldowns und 30s-Anlege-/Shared-CDs sitzen jetzt auf einer eigenen Overlay-Ebene über der Cooldown-Uhr (keine halb abgedunkelten Ziffern mehr, keine doppelten Fremd-Timer) vor einem dezenten dunklen Lesestreifen.
- **Butterweicher Countdown & Laufzeitbalken.** Statt grober 0,25-s-Schritte treibt jetzt ein frame-synchroner `OnUpdate`-Driver (im Leerlauf komplett aus) die Ziffern und den nativen `StatusBar`-Balken flüssig herunter – inklusive exakter Zehntel unter 10 Sekunden ohne `10.0`-Sprung.
- **Schlankere Trinket-Menü-Defaults & sauberes Speichern.** Neue Profile starten jetzt direkt ohne Dock-Hintergrund und öffnen das Flyout per **Rechtsklick** (Horizontal, Kompakt-Grid, 40 px und alle drei Signal-Hervorhebungen an; bestehende Profile bleiben unverändert). Zudem bewahrt `InitDB` gespeicherte Presets, Auto-Queue-Listen, Favoriten, versteckte Trinkets und gelernte Buff-Dauern ab sofort zuverlässig über `/reload` hinweg.
- **Nach dem Update von 1.2.0 oder 1.2.1** reicht ein kurzes `/reload`. Kommst du von 1.1.x oder älter, starte WoW einmal komplett neu, damit die neuen Trinket-Menü-Dateien geladen werden.

## 1.2.1

- **Clean startup without keybinding warning.** Removed the duplicate `HIVECOMBAT` binding header attribute from `Bindings.xml` so WoW no longer logs `Binding header HIVECOMBAT was attempted to be loaded more than once` on login or `/reload`.
- **Realistic Trinket Menu preview.** The `/hc` options preview now shows **Blackhand's Breadth** (active Forever on-use buff with timer and `T1`) alongside **Hand of Justice** (calm passive slot with `T2` and no cooldown).
- **After updating from 1.2.0,** a quick `/reload` is all you need. Coming from 1.1.x or older, restart WoW once so the new Trinket Menu files load.

---

- **Sauberer Start ohne Tastaturbelegungs-Warnung.** Das doppelte `HIVECOMBAT`-Header-Attribut in `Bindings.xml` ist entfernt, sodass WoW beim Einloggen und `/reload` keine `LUA_WARNING` mehr ausgibt.
- **Realistische Trinket-Menü-Vorschau.** Die Vorschau unter `/hc` zeigt jetzt **Blackhand's Breadth** (aktiver Forever-On-Use-Buff mit Timer und `T1`) neben **Hand of Justice** (ruhiger passiver Slot mit `T2` ohne CD).
- **Nach dem Update von 1.2.0** reicht ein kurzes `/reload`. Kommst du von 1.1.x oder älter, starte WoW einmal komplett neu, damit die neuen Trinket-Menü-Dateien geladen werden.

## 1.2.0

- **Optional Trinket Menu (built for WoW Forever).** Turn it on under `/hc` → **Items & loot → Trinket Menu** to get a clean two-slot dock for Slots 13 and 14. Hover or click to open a combat-safe bag flyout (Compact Grid or Detail List): left-clicking swaps or queues into the slot you hovered, right-clicking into the other slot, so swapping feels quick and natural.
- **Hotkeys for both slots.** Bind Slot 13 and Slot 14 straight from the Trinket Menu page, via Quick bind (`/hc kb` or `/hc tkb`), or in WoW's own Key Bindings menu.
- **Live buff, equip-CD and shared-CD tracking.** Active on-use buffs count down in green right on the slot (using a full WoW Forever 1.60.1 catalog plus out-of-combat self-learning for future items). The 30-second swap cooldown and short shared burst lockouts highlight in amber with a bottom progress bar so they stand out cleanly from long item cooldowns.
- **Combat-Queue, 1-click presets, Auto-Queue & optional Mount Auto-Swap.** Clicking a trinket or preset mid-fight queues the swap with a mini-icon badge and swaps the moment combat, casting or looting ends. Set per-spec Auto-Queue priority lists with automatic active-buff protection, a Stop-Anchor, 30-second pre-swapping and `Alt + Right-click` pause, plus optional automatic mount-trinket swapping.
- **Always-on mount & utility trinket warning.** Even if you leave the Trinket Menu dock off, **Combat guard** now flags `MOUNT TRINKET` or `UTILITY TRINKET` in dungeons and raids whenever you're dismounted or in combat with Carrot on a Stick, a teleporter or another non-combat trinket equipped.
- **Restart WoW once after updating** so the new files load cleanly.

---

- **Optionales Trinket-Menü (optimiert für WoW Forever).** Unter `/hc` → **Gegenstände & Beute → Trinket-Menü** einschaltbar: ein kompaktes 2-Slot-Dock für Slot 13 und 14 mit kampfsicherem Taschen-Flyout (Kompakt-Grid oder Detail-Liste). Linksklick tauscht bzw. merkt dynamisch für den gehoverten Slot vor, Rechtsklick für den anderen Slot.
- **Hotkeys für beide Slots.** Belege Slot 13 und Slot 14 direkt auf der Trinket-Menü-Seite, per Schnell-Belegung (`/hc kb` oder `/hc tkb`) oder über die normale WoW-Tastaturbelegung.
- **Aktive Buff-Laufzeit, 30s-Anlege-CD & Shared-CD.** Laufende On-Use-Buffs ticken in Smaragdgrün direkt auf dem Slot mit (inkl. WoW-Forever-1.60.1-Katalog und Selbstlernen außerhalb des Kampfs). Der 30-Sekunden-Wechsel-CD und kurze gemeinsame Burst-Sperren heben sich in Amber samt Laufzeitbalken sauber von langen Item-CDs ab.
- **Combat-Queue, 1-Klick-Presets, Auto-Queue & optionaler Reit-Trinket-Wechsel.** Klicks im Kampf oder beim Zaubern reihen den Wechsel per Mini-Icon-Badge ein und tauschen im ersten freien Moment danach. Dazu gibt es Pro-Spec-Presets, eine visuelle Auto-Queue (wartet aktive Buffs ab, Stop-Anker, 30s-Vorab-Wechsel, Pause per `Alt + Rechtsklick`) sowie optionalen automatischen Reit-Trinket-Wechsel.
- **Dauerhafte Warnung bei Reit- oder Utility-Trinkets.** Auch wenn das Trinket-Menü aus bleibt, warnt der **Kampfwächter** in Dungeons und Raids mit `MOUNT TRINKET` bzw. `UTILITY TRINKET`, sobald du zu Fuß oder im Kampf noch Karotte am Stiel, einen Teleporter oder ein anderes Nicht-Kampf-Trinket trägst.
- **Starte WoW nach dem Update einmal komplett neu,** damit die neuen Dateien geladen werden.

## 1.1.3

- **Fury Gore Drinker charges.** If you talent **Gore Drinker**, a new field right beside Flurry on your Fury tile shows your active healing charges (up to 3, 8 s) and remaining time natively. It stays hidden unless you talent it, can be reordered with the rest of your Fury row, and can be switched off anytime in `/hc` -> **Warrior -> Fury**.
- **Optional `NO REND` for Fury and Protection Warriors.** **Arms** keeps its missing-Rend reminder on by default for Bloodthrill, and now **Fury** (including Fury-Prot with Defiance) and **Protection** can switch on the same movable `NO REND` chip optionally (off by default). It still hides cleanly once your target hits 20% health or below.
- **After updating from 1.1.0, 1.1.1, or 1.1.2,** a quick `/reload` is all you need. Coming from 1.0.x or older, restart WoW once so the new files load.

---

- **Gore-Drinker-Ladungen für Furor.** Wenn du **Gore Drinker** geskillt hast, zeigt dir ein neues Feld direkt neben Schlaghagel auf deiner Furor-Kachel deine aktiven Heilladungen (bis zu 3, 8 s) samt Restzeit nativ an. Ohne Talent bleibt es ausgeblendet, lässt sich in der Furor-Reihenfolge frei verschieben und jederzeit unter `/hc` -> **Krieger -> Furor** abschalten.
- **Optionales `NO REND` auch für Furor und Schutz.** Bei **Waffen** bleibt der Hinweis auf fehlendes Verwunden wegen Bloodthrill standardmäßig an; ab sofort können auch **Furor** (inkl. Fury-Prot mit Trotz) und **Schutz** denselben einzeln verschiebbaren `NO REND`-Chip optional zuschalten (standardmäßig aus). Ab 20 % Zielleben blendet er sich weiter automatisch aus.
- **Nach dem Update von 1.1.0, 1.1.1 oder 1.1.2** reicht ein kurzes `/reload`. Kommst du von 1.0.x oder älter, starte WoW einmal komplett neu.

## 1.1.2

- **Windfury & Extra Attack cards alongside MSBT.** Fixed a compatibility issue where MSBT's updated `"MSBT combat"` filter (which now carries a disabled second row like Blizzard's default) stopped HIVE Combat from showing Windfury, extra attack, and other combat-log cards. HIVE now reads that layout cleanly again without touching MSBT's filter, works even if `"MSBT combat"` sits in slot 1, and handles uncolored non-combat events without blocking proc cards.
- **After updating from 1.1.0 or 1.1.1,** a quick `/reload` is all you need. Coming from 1.0.x or older, restart WoW once so the new files load.

---

- **Windfury- & Extra-Angriff-Karten zusammen mit MSBT.** Ein Kompatibilitätsproblem mit MSBTs aktualisiertem Filter „MSBT combat“ ist behoben: Durch eine deaktivierte zweite Filterzeile (wie bei Blizzards Standardfilter) hatte HIVE Combat Windfury-, Extra-Angriff- und andere Kampflog-Karten verworfen. HIVE liest den Filter jetzt wieder sauber mit, ohne MSBT anzufassen, erkennt ihn auch auf Platz 1 und übergeht ungefärbte Nicht-Kampf-Ereignisse sauber.
- **Nach dem Update von 1.1.0 oder 1.1.1** reicht ein kurzes `/reload`. Kommst du von 1.0.x oder älter, starte WoW einmal komplett neu.

## 1.1.1

- **Rumination proc card.** Equipping **Rumination** (one-hand sword) now shows a `RUMINATION` proc hit card beside your target whenever its retry strike lands after a miss, without mixing in regular physical abilities.
- **Easier-to-spot Undermine Real reminder.** The coin warning is slightly larger and now sits on a subtle dark backing with a slim gold (or green on `+1 Real`) edge, so it stays easy to read against busy dungeon floors.
- **Module filter counts.** In `/hc`, **Enabled** and **Disabled** under **All modules** now show how many modules fall into each group in parentheses. When a filter is empty (`0`), it dims out until something changes.
- **After updating from 1.1.0,** a quick `/reload` is all you need. Coming from 1.0.x or older, restart WoW once so the new files load.

---

- **Proc-Karte für Rumination.** Wenn du **Rumination** (Einhandschwert) trägst, zeigt dir HIVE jetzt eine `RUMINATION`-Karte neben dem Ziel, sobald der Nachschlag nach einem Fehlschlag trifft – ganz ohne fremde physische Fähigkeiten mitzuzählen.
- **Besser lesbare Undermine-Real-Warnung.** Die Münz-Erinnerung ist etwas größer geworden und liegt jetzt auf einem dezenten dunklen Hintergrund mit feinem goldenem (bzw. grünem bei `+1 Real`) Randstreifen, damit sie auch vor unruhigen Dungeon-Böden sauber raussticht.
- **Modulanzahl im Filter.** In `/hc` zeigen **Eingeschaltet** und **Ausgeschaltet** unter **Alle Module** jetzt in Klammern an, wie viele Module gerade dazugehören. Steht ein Filter auf `0`, ist er ausgegraut, bis sich wieder etwas ändert.
- **Nach dem Update von 1.1.0** reicht ein kurzes `/reload`. Kommst du von 1.0.x oder älter, starte WoW einmal komplett neu.

## 1.1.0

- **Open `/hc` to see your modules.** Under All modules, filter by Enabled or Disabled. Click a name for settings or use the switch to turn off the whole module, including its sounds. Your choices stay saved. Paused tells you when your talents or Warnings only are keeping something quiet.
- **A quieter HUD.** Regular warnings are now a single line with an icon and a thin color stripe. A missed taunt still shows in red. Proc hits sit beside your target.
- **Pre-Cast timeline.** The new timeline runs from `in 1.3 s` to `Now`. Try the silent 6-second test in the menu. Pre-Cast is off on fresh installs. Updates keep your setting.
- **Undermine Real** shows a small coin after dungeon bosses. Hover for the boss and today's count, or click to hide it. Looting the currency shows the amount briefly, e.g. `+2 Real` from Baron Rivendare. Switching the module off stops daily tracking.
- **Restart WoW once after updating** to load the new files. Your settings carry over. You can revisit setup with `/hc intro`.

---

- **Mit `/hc` siehst du alle Module.** Unter „Alle Module“ kannst du nach „Eingeschaltet“ und „Ausgeschaltet“ filtern. Ein Klick auf den Namen öffnet die Einstellungen. Der Schalter rechts schaltet das ganze Modul samt Tönen aus. Deine Auswahl bleibt gespeichert. „Pausiert“ siehst du zum Beispiel, wenn „Nur Warnungen“ aktiv ist.
- **Ruhigere Anzeigen im Kampf.** Warnungen stehen in einer Zeile mit Symbol und feinem Farbstreifen. Ein verfehlter Spott bleibt rot. Proc-Treffer stehen neben deinem Ziel.
- **Pre-Cast-Zeitlinie.** Die Anzeige wechselt von `in 1,3 s` auf `Jetzt`. Im Menü kannst du sie sechs Sekunden lang ohne Ton testen. Bei Neuinstallationen ist Pre-Cast aus. Beim Update bleibt deine Einstellung erhalten.
- **Undermine Real** zeigt nach einem Dungeon-Boss eine kleine Münze. Fahr für den Bossnamen und den Tagesstand mit der Maus darüber. Ein Klick blendet sie aus. Nach dem Loot siehst du kurz den Zuwachs, etwa `+2 Real` bei Baron Rivendare. Schaltest du das Modul aus, stoppt auch die Tageszählung.
- **Starte WoW nach dem Update einmal komplett neu**, damit alle neuen Dateien laden. Deine Einstellungen bleiben erhalten. Mit `/hc intro` kannst du den Einstieg noch mal öffnen.

## 1.0.4

- **Mage: live Fire Vulnerability (Scorch) debuff timer & stacks** · With **Improved Scorch** learned, a compact timer tile now appears beside your Mage tile in combat whenever your enemy target carries your **Fire Vulnerability** debuff — showing remaining seconds (turning amber at 3–5 s and red below 3 s so you can refresh before 5 stacks fall off), a top duration bar, and your `1–5` stack count in the corner chip. When the debuff is missing, `NO SCORCH` still flags it right below the tile.
- **Works across every Improved Scorch build** · Both the Fire Vulnerability timer and `NO SCORCH` now trigger directly from **Improved Scorch** instead of requiring Heating Up, so Deep Fire, Frostfire (`0/29/22`), Arcane-Fire (`31/20/0`) and leveling builds all get them automatically. The timer can be unlinked and moved freely in `/hc unlock`, or toggled separately under **My class → Fire**.
- **After updating** a simple `/reload` is enough if you are already on `1.0.0`–`1.0.3`. Coming from `0.92.x` or earlier, restart WoW completely once so the `1.0.0` graphics and timer font load.

---

- **Magier: Live-Debuff-Timer & Stapel für Feuerverwundbarkeit (Versengen)** · Mit geskilltem **Verbessertem Versengen** erscheint im Kampf jetzt ein kompaktes Timer-Feld neben deiner Magier-Kachel, solange dein feindliches Ziel deinen **Feuerverwundbarkeit**-Debuff trägt – mit Restsekunden (bei 3–5 s bernstein, unter 3 s rot, damit dir 5 Stapel nie unbemerkt auslaufen), Laufzeitbalken oben und `1–5`-Stapelzahl im Eck-Chip. Fehlt der Debuff, warnt weiterhin `NO SCORCH` unter der Kachel.
- **Für alle Builds mit Verbessertem Versengen** · Sowohl der Feuerverwundbarkeits-Timer als auch `NO SCORCH` hängen jetzt direkt an **Verbessertem Versengen** statt an Aufheizen – damit laufen Deep Fire, Frostfeuer (`0/29/22`), Arkan-Feuer (`31/20/0`) und Leveling-Builds direkt ab Werk. Der Timer lässt sich im `/hc unlock` abdocken und frei verschieben sowie unter **Meine Klasse → Feuer** getrennt ein- und ausschalten.
- **Nach dem Update** reicht ein `/reload`, wenn du schon auf `1.0.0`–`1.0.3` bist. Kommst du von `0.92.x` oder älter, starte WoW einmal komplett neu für die Grafiken und Timer-Schrift aus `1.0.0`.

## 1.0.3

- **Fury Warrior: Whirlwind now leads Execute in the Execute phase** · With **Whirlwind first** (the default), your Fury cue now suggests **Whirlwind before Execute** below 20% target health outside Defensive Stance, while Bloodthirst stays behind Execute (`WW > Execute > BT`). The moment Whirlwind is on cooldown or you dip below 25 rage, the cue switches straight to `EXEC`. Switching to **Bloodthirst first** or tanking in Defensive Stance (Fury-Prot) keeps `Execute` ahead of Bloodthirst.
- **Two new Phase-1 raid weapon proc cards** · Added built-in target damage proc cards for **Buriza-Do Kyanon** (`BURIZA-DO`, Frost) and **Riftbite** (`RIFTBITE`, Arcane) with automatic same-school conflict guards (Frost enchants, Bulwark of Lost Seasons, Yjn'raathma, Ring of Root and Star, and other Frost/Arcane proc items).
- **Pre-Cast Timer is now opt-in on fresh installs** · New profiles start with the Pre-Cast Timer switched off so it only runs when you want it — the welcome intro points it out for cast-time specs, and you can turn it on anytime under **Helpers → Raid assist** (or via `/hc intro`). Existing profiles keep their saved setting untouched.
- **After updating** a simple `/reload` is enough if you are already on `1.0.0`–`1.0.2`. Coming from `0.92.x` or earlier, restart WoW completely once so the `1.0.0` graphics and timer font load.

---

- **Furor-Krieger: Wirbelwind liegt in der Hinrichten-Phase jetzt vor Hinrichten** · Mit der Standard-Einstellung **Wirbelwind zuerst** empfiehlt das Furor-Hinweis-Feld unter 20 % Zielleben außerhalb der Verteidigungshaltung jetzt **Wirbelwind vor Hinrichten**, während Blutdurst hinter Hinrichten bleibt (`WW > Hinrichten > BT`). Sobald Wirbelwind auf Abklingzeit ist oder du unter 25 Wut fällst, springt der Hinweis sofort auf `EXEC`. Mit **Blutdurst zuerst** oder als Fury-Prot in Verteidigungshaltung bleibt `Hinrichten` wie gewohnt vor Blutdurst.
- **Zwei neue Phase-1-Raid-Waffen-Procs** · **Buriza-Do Kyanon** (`BURIZA-DO`, Frost) und **Riftbite** (`RIFTBITE`, Arkan) sind jetzt direkt als Ziel-Schadenskarten eingebaut – inklusive automatischem Gleichschul-Konfliktschutz (u. a. Frost-Verzauberungen, Bulwark of Lost Seasons, Yjn'raathma, Ring of Root and Star und weitere Frost-/Arkan-Proc-Items).
- **Pre-Cast-Timer jetzt optional bei Neuinstallationen** · Neue Profile starten mit ausgeschaltetem Pre-Cast-Timer, sodass er nur läuft, wenn du ihn wirklich möchtest – der Willkommensbildschirm weist für Castzeit-Specs direkt darauf hin, und einschalten lässt er sich jederzeit unter **Helfer → Raid-Hilfe** (oder im `/hc intro`). Bestehende Profile behalten ihre bisherige Einstellung unverändert.
- **Nach dem Update** reicht ein `/reload`, wenn du schon auf `1.0.0`–`1.0.2` bist. Kommst du von `0.92.x` oder älter, starte WoW einmal komplett neu für die Grafiken und Timer-Schrift aus `1.0.0`.

## 1.0.2

- **Consumable Bar tooltips now show effects on flasks & 1-hour elixirs too** · Long-duration consumables (such as Elixir of the Mongoose, flasks, Zanza potions, and 1-hour elixirs in both English and German) now show their full effect line when you hover over them instead of only the title.
- **After updating** a simple `/reload` is enough if you are already on `1.0.0` or `1.0.1`. Coming from `0.92.x` or earlier, restart WoW completely once so the `1.0.0` graphics and timer font load.

---

- **Verbrauchsleisten-Tooltips zeigen jetzt auch Effekte bei Fläschchen & 1-Stunden-Elixieren** · Verbrauchsgüter mit Laufzeit ab einer Stunde (wie Elixier des Mungos, Fläschchen, Zanza-Tränke und 1-Stunden-Elixiere auf Englisch und Deutsch) zeigen beim Überfahren jetzt ebenfalls ihre volle Wirkung statt nur des Namens.
- **Nach dem Update** reicht ein `/reload`, wenn du schon auf `1.0.0` oder `1.0.1` bist. Kommst du von `0.92.x` oder älter, starte WoW einmal komplett neu für die Grafiken und Timer-Schrift aus `1.0.0`.

## 1.0.1

- **Off-hand stones & oils work out of the box** · Applying a sharpening stone, weightstone or weapon oil onto your off-hand (for example right-clicking a Dense Sharpening Stone onto your off-hand while running a Dense Weightstone or Windfury on your main hand) now shows its remaining duration right away without having to switch the slot's hand setting first. Exact enchant-ID matching keeps different stones, oils and imbues cleanly separated, while explicit `OH` and `MH + OH` settings stay strict as configured.
- **Full Classic & WoW Forever buff-food catalog** · Added all remaining leveling, fishing, Classic and Forever `Well Fed` foods (including Longjaw Mud Snapper, Mithril Head Trout, Spotted Yellowtail, Rainbow Fin Albacore, Jungle Stew, Windblossom Berries and Forever duplicate IDs for Grilled Squid and Tender Wolf Steak), plus Rumsey Rum Light/Dark and Blackfathom Sharpening Stone. Existing bar slots pick up their `Well Fed` timer automatically on load.
- **After updating** a simple `/reload` is enough if you are already on `1.0.0`. Coming from `0.92.x` or earlier, restart WoW completely once so the `1.0.0` graphics and timer font load.

---

- **Wetzsteine & Waffenöle auf der Nebenhand laufen sofort** · Wenn du einen Wetzstein, Gewichtsstein oder ein Waffenöl auf deine Nebenhand aufträgst (etwa per Rechtsklick einen Verdichteten Wetzstein auf die Nebenhand, während auf der Waffenhand ein Gewichtsstein oder Windfury liegt), zeigt die Verbrauchsleiste jetzt direkt die Laufzeit an, ohne dass du vorher die Hand-Einstellung im Menü umstellen musst. Durch den exakten Enchant-ID-Abgleich bleiben verschiedene Steine, Öle und Imbues sauber getrennt; ausdrücklich gewählte `OH`- und `MH + OH`-Slots prüfen weiterhin strikt wie eingestellt.
- **Vollständiger Classic- & WoW-Forever-Buff-Food-Katalog** · Alle noch fehlenden Level-, Angel-, Classic- und Forever-`Satt`-Gerichte sind jetzt im Katalog (darunter Langkiefer-Schlammschnapper, Mithrilkopfforelle, Tüpfelgelbschwanz, Regenbogenflossenthunfisch, Dschungeleintopf, Windblütenbeeren sowie Forever-Duplikat-IDs für Gegrillten Kalmar und Zartes Wolfsteak), außerdem Rumsey-Rum (Hell/Dunkel) und der Tiefschwarze-Grotte-Wetzstein. Bereits abgelegte Slots erkennen ihren `Satt`-Timer nach dem Laden automatisch.
- **Nach dem Update** reicht ein `/reload`, wenn du schon auf `1.0.0` bist. Kommst du von `0.92.x` oder älter, starte WoW einmal komplett neu für die Grafiken und Timer-Schrift aus `1.0.0`.

## 1.0.0

- **Seal Twisting, Windfury Totem & CPU** · After a twist, HIVE can separate overlapping Command and Righteousness hits on unbroken echo chains and spot more single hits before Holy Strike. More Windfury Totem hits keep their damage numbers through misses and quick target swaps. Across five Paladin replays in Lua, 1.0 used **24% less CPU time** on average than 0.92.3.
- **Getting started with 1.0** · Fresh installs open a talent-matched welcome screen (`/hc intro`). Upgrades shift only untouched defaults once and keep custom layouts (**Layout > Position & grid > Restore layout**).
- **Five menu sections & crisp art** · `/hc` organizes **My class**, **Warnings**, **Messages**, **Layout** and **Helpers** with live search, a **3-phase preview**, sharper multi-size art and **Normal** or **Large** menu text.
- **Side groups & Consumable Bar** · Detach individual groups in `/hc unlock` or choose **Reattach**. Your main cue stays centered (including icon and label together on compact Protection Paladin and Protection Warrior), and preview proc cards stay clear of other preview frames. Each spec's Consumable Bar now holds up to **24 slots** with clear full/duplicate drop feedback; keybinds get their own line, hovering shows an item's effect (with the bonus on food), holding `Shift` reveals details, and list changes made in combat apply once the fight ends.
- **Warnings & calmer defaults** · Warnings stay visible while mounted. Run **Missed interrupts & taunts** without proc cards and toggle **Warnings only** without losing settings. `RAN A RED`, screen flash and routine animations start off. **Emergency pull horn** stays on for your pulls with a dead or offline healer. The combat timer uses fixed-width digits. The Undermine Real card puts the boss name first.
- **After updating** restart WoW completely once for new graphics and the combat timer font. Run `/reload` only if prompted for combat log setup.

---

- **Seal Twisting, Windfury-Totem & Rechenzeit** · Nach einem Twist ordnet HIVE überlappende Treffer von Seal of Command und Righteousness bei lückenloser Echo-Kette besser zu und erkennt mehr Einzeltreffer kurz vor Holy Strike. Bei Fehlschlägen oder schnellen Zielwechseln siehst du häufiger den passenden Betrag zum Windfury-Totem-Treffer. In fünf Paladin-Lua-Replays brauchte HIVE im Schnitt **24% weniger CPU-Zeit** als in 0.92.3.
- **Umstieg auf 1.0** · Neuinstallationen öffnen einen Willkommensbildschirm passend zu deinen Talenten (`/hc intro`). Beim Update verschiebt HIVE nur unberührte Standardplätze (**Darstellung > Position & Raster > Layout zurück**).
- **Fünf Menübereiche & neue Symbole** · `/hc` ordnet sich in **Meine Klasse**, **Warnungen**, **Meldungen**, **Darstellung** und **Helfer** mit Live-Suche und **3-Phasen-Vorschau**. Schriftzug und Symbole haben mehrere Größen. **Normal** und **Groß** ändern nur die Menüschrift.
- **Seitengruppen & Verbrauchsleiste** · Mit `/hc unlock` kannst du Gruppen einzeln lösen und wieder **Anheften**. Dein Haupthinweis bleibt mittig (auch bei kompaktem Schutzpaladin und Schutzkrieger als gemeinsame Gruppe aus Symbol und Schild), und Beispielkarten weichen anderen Vorschauen aus. Die Verbrauchsleiste fasst jetzt bis zu **24 Plätze pro Spec** mit klarer Rückmeldung bei voller Liste oder Duplikaten; belegte Tasten bekommen eine eigene Zeile, beim Überfahren siehst du direkt Wirkung und Essensbonus, mit `Shift` die Details, und Änderungen im Kampf greifen nach Kampfende.
- **Warnungen & ruhigere Werkseinstellungen** · Warnungen bleiben beim Reiten sichtbar. **Verfehlte Unterbrecher & Spotts** laufen ohne Proc-Karten, **Nur Warnungen** behält deine Einstellungen. `RAN A RED`, Bildschirm-Blitz und Routineanimationen sind ab Werk aus, die **Notfallhupe** bleibt bei totem oder offline Heiler für eigene Pulls an. Der Kampf-Timer hat jetzt gleich breite Ziffern. Undermine Real zeigt den Bossnamen zuerst.
- **Nach dem Update** starte WoW einmal komplett neu, damit neue Grafiken und die Schrift für den Kampf-Timer laden. Ein `/reload` brauchst du nur, wenn HIVE dich zur Einrichtung des Kampflogs auffordert.

Older versions are on [CurseForge](https://www.curseforge.com/wow/addons/hive-combat/files/all).
