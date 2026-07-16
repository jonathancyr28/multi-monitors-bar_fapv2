# FIX-TO-DO — multi-monitors-bar@frederykabryan

Registre des correctifs issus de la revue de code du 2026-07-15 (GNOME Shell 50.1, extension v44).
Chaque finding critique a été contre-vérifié manuellement dans le code ; les références upstream ont été validées contre la source GNOME Shell 50.1 installée.

**Sévérité :** 🔴 critique · 🟠 majeur · 🟡 mineur

> **Note de version (2026-07-15).** La revue a été faite sur la **v44 installée** (= commit `fd9ad16` + un patch local sur mmpanel.js). La branche `fixes/code-review-2026-07` est basée sur **v45** (`c81fc45`) : les numéros de ligne peuvent avoir dérivé dans les 3 fichiers modifiés par la v45 (`mmpanel.js`, `mmoverview.js`, `mirroredIndicatorButton.js`). État vérifié à v45 :
> - **Corrigé par la v45** : le hook `'destroy'` du panneau (équivalent du patch local) + `connectObject` sur les boxes du panneau principal.
> - **Toujours présents à v45 (vérifié)** : PAN-1 (`_cleanup` ne détruit toujours pas les indicateurs, ligne ~600), OVR-3 (spacer/`notify::allocation`, lignes ~668/1633), MIR-1 (restauration des menus uniquement à la fermeture), MIR-2 (`remove_all_children` ligne ~1580).
> - **À re-vérifier** : OVR-1 — `_thumbnailsBox` est désormais parenté via une nouvelle classe (lignes ~445-458) ; le cycle de vie reste à auditer. OVR-6/7/8 dépendent de cette refonte.
> - **Intacts (fichiers identiques v44→v45)** : tous les findings EXT-*, LAY-*, SIC-*, CAL-*, DOCK-*, SHOT-*, PREF-*, CONST-*, COM-*.

---

## Priorités immédiates (ordre de correction recommandé)

| # | ID | Fichier | Résumé |
|---|----|---------|--------|
| 1 | EXT-1 | extension.js | `mmPanel` vidé après création des panneaux → registre vide à chaque enable |
| 2 | SIC-1 + SIC-2 | statusIndicatorsController.js | Indicateurs perdus/détruits au disable (splice pendant forEach + `panel` collant) |
| 3 | MIR-1 | mirroredIndicatorButton.js | Destruction miroir menu ouvert → shell cassé jusqu'au redémarrage |
| 4 | X-1 (pattern) | mmpanel / mmoverview / mmcalendar | Cleanup JS jamais exécuté par la cascade destroy C (PAN-1, OVR-2, CAL-1, CAL-3) |
| 5 | OVR-1 | mmoverview.js | `_thumbnailsBox` jamais parenté ni détruit → 12 connexions fuient par cycle |

---

## Sujet transversal X-1 — cascade destroy C vs overrides JS `destroy()`

La destruction en cascade côté C de Clutter n'invoque **jamais** les overrides JS de `destroy()` — seuls les handlers du signal `'destroy'` sont exécutés. Le correctif type existe déjà dans le dépôt : `mmpanel.js:351-357` (hook `this.connect('destroy', …)`).

| Statut | ID | Fichier:lignes | Sévérité | Problème | Correctif |
|--------|----|----------------|----------|----------|-----------|
| ☐ | PAN-1 | mmpanel.js:595-598 | 🟠 | `_cleanup()` ne fait que déconnecter 2 signaux par indicateur ; les `destroy()` JS des indicateurs (AppMenuButton, MirroredIndicatorButton) ne s'exécutent jamais → fuites `global.display`, `Main.overview`, timers | Appeler `this._destroyIndicator(role)` pour chaque rôle au lieu de `_disconnectIndicatorSignals` seul |
| ☐ | OVR-2 | mmoverview.js:1402, 1612-1619 | 🔴 | `MultiMonitorsControlsManager.destroy()` inatteignable : `MultiMonitorsOverviewActor` n'a pas d'override, la cascade C saute le cleanup (monitors-changed, `_stateAdjustment`, timeouts restent actifs après disable) | Hook `this.connect('destroy', …)` dans le ControlsManager, comme mmpanel.js:357 |
| ☐ | CAL-3 | mmcalendar.js:805-828 | 🟠 | `destroy()` du DateMenuButton atteignable seulement via `_destroyIndicator` (toggle du réglage), pas au disable ; `_cleanupClock()` nettoie des champs du fallback mort, pas le binding upstream | Passer le cleanup sur hook `'destroy'` + défaire le binding horloge upstream |
| ☐ | CAL-C20 | mmcalendar.js:91-98, 237-240, 299-305, 411-415 | 🟡 | (code mort fallback) overrides `destroy()` sur des enfants du menu → même piège si jamais atteints | Supprimer avec le fallback (CAL-4) ou convertir en hooks `'destroy'` |

---

## extension.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | EXT-1 | 302 vs 319-322 | 🔴 | `showPanel()` crée les panneaux (synchrone) **avant** `setMMPanelArrayRef`, puis `mmPanel.length = 0` efface ce qui restait d'un enable précédent → `mmPanel` vide après chaque enable : transfert d'indicateurs mort (`_findPanel` → null), `_popPanel` dépaire au teardown. Le chemin resume (460-465) fait le bon ordre | Déplacer les lignes 319-322 **avant** la ligne 299 |
| ☐ | EXT-2 | 327-342 | 🟠 | `PanelModule.PANEL_ITEM_IMPLEMENTATIONS` n'est pas exporté sur 45-50 → `TypeError` ligne 334 dès qu'un rôle manque de `statusArea` (lock/unlock → `_updateBox` avorté, indicateurs du panneau principal restent cachés) | Garde `const impls = PanelModule.PANEL_ITEM_IMPLEMENTATIONS ?? {};` ou déléguer à `this._mainPanelEnsureIndicator` sauvegardé |
| ☐ | EXT-3 | 163-169, 279-285 | 🟡 | `org.gnome.mutter workspaces-only-on-primary` écrit mais jamais restauré au disable (contrairement au réglage dash-to-dock, géré 99-124) | Sauvegarder la valeur initiale au enable, restaurer au disable |

---

## mmlayout.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | LAY-1 | 152-198 | 🟡 | `_geometryFightCount` jamais remis à zéro sur le chemin du succès (early-return :156 avant le reset :179-181) → `_geometryGiveUp` se verrouille après 6 perturbations ponctuelles, le panneau cesse de se réaligner | Remettre le compteur à 0 quand `_geometryNeedsUpdate()` est faux dans `_onAllocationChanged` |
| ☐ | LAY-2 | 496-504 vs 250-253 | 🟡 | Watchers blur-my-shell déconnectés dans `hidePanel()` mais créés uniquement au constructeur → perdus après tout cycle hide/show (suspend/resume, toggle du réglage) | Recréer les watchers dans `showPanel()` |
| ☐ | LAY-3 | 668-677 | 🟡 | Timers de retry blur (500 ms–10 s) capturent le panneau, annulés seulement dans `hidePanel()`, pas dans `_popPanel()` → panneau disposé passé à blur-my-shell au débranchement | Tracker les timers par panneau et les annuler dans `_popPanel()` |

---

## mmpanel.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | PAN-1 | 595-598 | 🟠 | Voir sujet X-1 | Voir sujet X-1 |
| ☐ | PAN-2 | 713-739 | 🟡 | `vfunc_allocate` sans gestion RTL (le Panel upstream inverse left/right selon `get_text_direction()`) | Inverser les boîtes left/right quand `this.get_text_direction() === Clutter.TextDirection.RTL` |
| ☐ | PAN-3 | 720, 729, 739 | 🟡 | `clip_to_allocation = true` assigné à chaque passe d'allocation (notify émis en pleine passe au 1er passage ; travail inutile ensuite) | Déplacer les 3 assignations dans `_init` (avec le `clip_to_allocation: true` du panneau, ligne 335) |
| ☐ | PAN-4 | 152-153 vs 233-257 | 🟡 | `_actionOnWorkspaceGroupNotifyId` (connexion sur un `Shell.App` longue durée) jamais déconnecté dans `destroy()` | Ajouter la déconnexion dans `destroy()` |
| ☐ | PAN-5 | 1226, 1245 | 🟡 | Index d'insertion `i + nChildren` calculé avant le retrait du conteneur → dégénère en « append » ; math trompeuse | Corriger ou simplifier en append explicite |
| ☐ | PAN-6 | 261-312 | 🟡 | `MultiMonitorsActivitiesButton` exporté, jamais instancié (retiré de `MULTI_MONITOR_PANEL_ITEM_IMPLEMENTATIONS`) ; son cleanup a le même piège X-1 s'il est ravivé | Supprimer, ou corriger le cleanup avant réutilisation |

---

## statusIndicatorsController.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | SIC-1 | 50 + 105-109 | 🔴 | `destroy()` passe le tableau **vivant** à `_transferBack`, qui `splice` ce même tableau pendant le `forEach` → un indicateur sur deux jamais restauré, puis détruit avec le panneau secondaire (Quick Settings/indicateurs tiers morts jusqu'au redémarrage du shell). Chemin exécuté à chaque disable et verrouillage d'écran | `this._transferBack(this._transfered_indicators.slice())` |
| ☐ | SIC-2 | 112-114 | 🟠 | Paramètre `panel` « collant » : résolu pour le premier élément puis réutilisé pour tous → les indicateurs transférés vers d'autres moniteurs échouent `contains()` et ne sont pas restaurés | Résoudre le panel **par élément** (variable locale dans le forEach quand l'argument est absent) |
| ☐ | SIC-3 | 61-90 | 🟠 | Changer le moniteur cible d'un indicateur déjà transféré = no-op silencieux (il n'est ni dans `Main.panel`, ni dans le lot « à rendre » ; `element.monitor` reste périmé) | Détecter le changement de mapping : transférer back puis re-transférer vers la nouvelle cible |
| ☐ | SIC-4 | 64 | 🟡 | `get_value()` retourne un `GLib.Variant` (toujours truthy) au lieu de `get_boolean()` → le test app-menu est toujours vrai, insertion à l'index 1 systématique | `this._settings.get_boolean(Constants.SHOW_APP_MENU_ID)` |
| ☐ | SIC-5 | 118-129 | 🟡 | Index d'origine jamais enregistré au transfert → restauration heuristique, ordre des indicateurs modifié | Enregistrer l'index enfant au transfert, restaurer à cet index |
| ☐ | SIC-6 | 142, 184-214 | 🟡 | `_ensureVitalsMirrorRightSide` n'existe nulle part (no-op permanent via `?.`) ; `_autoTransferIndicatorByPattern`/`_getFirstExternalMonitorIndex` sans appelant | Supprimer le code mort |

---

## mirroredIndicatorButton.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | MIR-1 | 3044, 3066-3078, 2959-2968, 3107-3156 (7 chemins de menu) | 🔴 | Restauration (handler `open-state-changed`, `setActive`/`add_style_pseudo_class` patchés, `sourceActor`, contraintes/`setPosition` du menu QS) uniquement via `restoreAfterClose` → destruction du miroir menu ouvert (débranchement moniteur, disable) laisse le menu réel ancré sur un acteur mort et le panneau principal dégradé en permanence | Tracker les ids/états de restauration sur `this` et exécuter la restauration inconditionnellement dans `_cleanup()` |
| ☐ | MIR-2 | 1626, 1771-1781, 1953-1961 | 🟠 | Rebuild toutes les 5 s : `remove_all_children()` déparente sans détruire ; chaque copie garde un handler `destroy` sur le label source → fuite mémoire illimitée + accumulation de handlers (Vitals, TopHat…) | `destroy_all_children()` (ou destroy explicite des copies) pour déclencher leurs handlers de déconnexion |
| ☐ | MIR-3 | 233, 982, 3431-3443 | 🟠 | Aucun watcher `destroy` sur l'indicateur source ; `_cleanup` déconnecte sans try/catch ni test de vie → si l'extension source est désactivée d'abord, exception qui avorte le reste du cleanup (fuite des signaux `global.display` en aval) | Watcher `'destroy'` sur la source pour invalider les refs ; try/catch par déconnexion |
| ☐ | MIR-4 | 183-211 | 🟠 | Early-returns `_markEmpty()` sautent `_setupSourcePresenceWatchers()` → un miroir dont la source est lente au login reste invisible en permanence | Poser les watchers de présence **avant** les early-returns |
| ☐ | MIR-5 | 979, 1900, 239-269 | 🟠 | Handlers `notify::allocation` appellent `set_size()` et basculent `visible`/`reactive` en pleine passe d'allocation (ré-entrance ; seule la variante QS :1414 a un garde) | Garde d'égalité systématique + différer les mutations via `GLib.idle_add` |
| ☐ | MIR-6 | 38-84 | 🟡 | `findIndexForActor` → -1 → `getWorkAreaForMonitor(-1)` = un CRITICAL mutter par passe pour les previews non mappées ; `get_frame_rect()` (:74) non gardé → exception possible = enfants restants non alloués | Garde `monitorIndex < 0` → fallback ; try/catch par enfant autour de `get_frame_rect` |
| ☐ | MIR-7 | 2367, 2375, 3316-3329 | 🟡 | Destruction pendant la fenêtre « prime » de 75 ms : `_cleanup` retire le timer et restaure l'opacité mais ne ferme pas le menu QS réel → il apparaît ouvert, ancré au miroir mort | Fermer le menu dans `_cleanup` si le prime est en cours |
| ☐ | MIR-8 | 612-621 vs 556-573 | 🟡 | Le rebuild du mode workspace détruit `_sourcePresenceSignals` sans jamais les recréer ; enfants `remove_child` sans destroy | Re-poser les watchers dans `_rebuildWorkspaceIndicatorMode` ; détruire les enfants retirés |
| ☐ | MIR-9 | 625 | 🟡 | `set_height(30)` du mode previews jamais réinitialisé au passage en mode name-label | `set_height(-1)` dans `_clearWorkspaceIndicatorContent` |
| ☐ | MIR-10 | 1399-1401 vs 1427-1430 | 🟡 | Déconnexion du handler précédent effectuée sur la **nouvelle** source (le champ est écrasé avant) → fuite + warning au 2e appel | Déconnecter de l'ancienne source avant d'assigner la nouvelle |
| ☐ | MIR-11 | 2493-2513 | 🟡 | Le même événement `BUTTON_PRESS` est réémis comme `button-release-event` 50 ms plus tard → handlers qui inspectent type/coords trompés | Ne pas réémettre l'événement périmé |
| ☐ | MIR-12 | 2055-2063 | 🟡 | `vfunc_event` ne gère que press/scroll → miroirs inertes au tactile (`TOUCH_BEGIN` géré par PanelMenu.Button upstream) | Traiter `TOUCH_BEGIN` comme un press |
| ☐ | MIR-13 | 3358-3361, 802, 1454-1520, 3301, 3373 | 🟡 | Code mort : `_overviewShowingId` jamais assigné, `_createClockDisplay`/`_monitorSize`/etc. inatteignables, timers nettoyés jamais créés — masque le vrai cycle de vie | Supprimer |

---

## mmoverview.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | OVR-1 | 516-517 | 🔴 | `_thumbnailsBox` créé mais **jamais parenté** (l'ajout au slider est dans un bloc commenté) et jamais détruit → ses 12 connexions (8× `Main.overview`, settings, `Main.layoutManager`, `global.display`, adjustment) fuient à chaque cycle enable/disable ; ses handlers construisent des vignettes + `BackgroundManager` après disable. Feature vignettes de fait morte | Soit parenter + détruire dans le teardown, soit retirer la feature (et OVR-6/7/8 avec) |
| ☐ | OVR-2 | 1402, 1612-1619 | 🔴 | Voir sujet X-1 | Voir sujet X-1 |
| ☐ | OVR-3 | 676 + 1501-1528 | 🟠 | `spacer.set_height()` synchrone depuis `notify::allocation` (le spacer est un frère dans le même BoxLayout → ré-entrance ; relayout par frame pendant l'animation d'overview) ; hauteur calculée possiblement **négative** (ghost plus haut que `y1` des contrôles primaires) | Différer via `GLib.idle_add` (pattern mmlayout.js:152-163) + `Math.max(0, …)` |
| ☐ | OVR-4 | 94-97, 165-167 | 🟠 | `connectObject()` retourne `undefined`, poussé comme id → `disconnect(undefined)` = un CRITICAL GObject **par fenêtre à chaque fermeture d'overview** ; `_doAddWindow` copié désynchronise les deux tableaux | S'appuyer uniquement sur `connectObject`/`disconnectObject` ; supprimer `_minimizedChangedIds` et les disconnects manuels |
| ☐ | OVR-5 | 974-1001 | 🟠 | `_launchApp` : handler `window-created` fuit si l'app n'ouvre pas de fenêtre en 5 s (destroy ne le déconnecte pas) ; chemin succès = double disconnect → un CRITICAL par lancement | Id partagé nullable, déconnexion unique, tracker le handler dans le teardown |
| ☐ | OVR-6 | 118-138 | 🟠 | `vfunc_allocate` vignette : double allocation (le chain-up emprunté = allocate natif St.Widget, `WorkspaceThumbnail` 45-50 n'en définit pas → écrase l'allocation manuelle), allocation d'un **petit-enfant** (`_viewport`), try/catch pouvant laisser une passe incomplète. Latent tant que OVR-1 n'est pas parenté | Supprimer l'override (le chain-up par défaut suffit) ou le réécrire proprement |
| ☐ | OVR-7 | 245-249 | 🟠 | `_init` ne définit pas `_maxThumbnailScale`, `_expandFraction`, `_shouldShow`, `_updateStateId` requis par les vfuncs GNOME 50 copiés via copyClass → boîtes d'allocation **NaN** dès parentage. Latent (OVR-1) | Initialiser les champs upstream 50.1 (workspaceThumbnail.js:616-625) |
| ☐ | OVR-8 | 62-73 | 🟠 | Hiérarchie `this → _contents → _viewport` inversée vs upstream (`this → _viewport → _contents`) → les méthodes copiées mettraient à l'échelle un viewport vide. Latent (OVR-1) | Aligner la hiérarchie sur upstream |
| ☐ | OVR-9 | 648, 651 | 🟡 | `_setVisibility`/`_onPageEmpty` n'existent pas sur la classe → `undefined.bind` lève un TypeError avalé par les catch « signal may not exist » ; connexions jamais établies | Supprimer ou implémenter les méthodes |
| ☐ | OVR-10 | 1502 | 🟡 | Off-by-one : `monitors.length < this._monitorIndex` devrait être `<=` | Corriger l'opérateur |
| ☐ | OVR-11 | 1459 | 🟡 | `monitors[this._monitorIndex].x` non gardé dans le handler monitors-changed → TypeError quand ce moniteur vient d'être débranché | Garde `undefined` avant déréférencement |
| ☐ | OVR-12 | 1301-1311 vs 1452 | 🟡 | `visible = false; opacity = 0` posés sur les `workspacesViews` du shell pendant la recherche, non restaurés au destroy → vue réelle cachée le reste de la session d'overview | Restaurer visible/opacity dans le teardown |
| ☐ | OVR-13 | 608 | 🟡 | `AppDisplay` upstream non destroy-safe (connexions `Shell.AppSystem`, folder settings, deferred work) → fuites par disable, `_redisplay()` sur acteur disposé aux installations d'apps | Déconnecter manuellement au teardown ou éviter cette instanciation |
| ☐ | OVR-14 | 816 vs 894 | 🟡 | `min-width` 100px vs 120px entre style de base et style focus → saut visuel permanent après un focus | Harmoniser les deux styles |
| ☐ | OVR-15 | 1278, 1306 | 🟡 | `console.debug` dans `_syncAppGridState`, exécuté par frame d'animation via `notify::value` | Retirer les logs |

---

## mmcalendar.js

Contexte : sur GNOME 45-50, `DateMenu.DateMenuButton` existe toujours → la branche fallback (lignes 620-784 + classes MultiMonitorsCalendar/TodayButton/EventsSection/NotificationSection/CalendarMessageList/DoNotDisturbSwitch/Placeholder) est du **code mort** — et cassé s'il était atteint.

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | CAL-1 | 612-617, 821-828 | 🔴 | `super._init()` upstream connecte `Main.sessionMode 'updated'` (jamais déconnecté) et crée un `DBusEventSource` (jamais détruit) → après disable, chaque lock/unlock exécute `_sessionUpdated()` sur le bouton détruit et **fuit un nouvel event source D-Bus** ; un handler empilé par cycle enable/disable | Déconnecter le signal sessionMode et détruire `_eventSource` dans le teardown (via hook `'destroy'`, cf. X-1) |
| ☐ | CAL-2 | via super._init (upstream dateMenu.js:761-773) | 🟠 | `MessagesIndicator` : connexions `Main.messageTray` survivent au bouton ; son handler destroy met `_settings = null` → `TypeError` à **chaque** événement de notification après disable | Déconnecter les signaux messageTray dans le teardown |
| ☐ | CAL-3 | 805-828 | 🟠 | Voir sujet X-1 (`_cleanupClock` nettoie les champs du fallback mort, pas le binding upstream) | Voir sujet X-1 |
| ☐ | CAL-4 | 147-152, 187, 620-784 | 🟡 | Fallback mort et auto-destructeur : `_onDestroy` inexistant → exception **après** l'init upstream complet → double `super._init()` + `_buildHeader()` dupliqué ; `SHOW_WEEKDATE_KEY` non exporté → `disconnect(0)` au destroy | Supprimer tout le fallback et les classes associées |
| ☐ | CAL-5 | 70, 711-712 | 🟡 | `DateMenu._isToday`/`_gDateTimeToDate` non exportés → TypeError à la première sélection de date (dans le fallback uniquement) | Supprimer avec CAL-4 |
| ☐ | CAL-6 | 232-234, 34 | 🟡 | `_appInstalledChanged()` appelé deux fois de suite ; import `ExtensionUtils` inutilisé | Nettoyer |

---

## mmdock.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | DOCK-1 | 69-70, 255-258 | 🟠 | `notify::height` du Dash (émis en pleine allocation) → `set_size`/`set_position` du parent en pleine passe → warnings « inside an allocation cycle », dock mal positionné une frame à l'ouverture de l'overview | Différer `_updatePosition()` via `GLib.idle_add` ou un later BEFORE_REDRAW |
| ☐ | DOCK-2 | 52 | 🟠 | `Dash.setMaxSize()` jamais appelé → `_adjustIconSize()` upstream court-circuite (`_maxWidth === -1`) : les icônes ne se réduisent jamais et débordent de l'écran avec beaucoup d'apps | `this._dash.setMaxSize(this._monitor.width, maxHeight)` dans `updateMonitor()`/`_updatePosition()` |
| ☐ | DOCK-3 | 162-166, 180-183, 199-203, 302-311 | 🟡 | Chemins d'erreur : ids de signaux nullés sans déconnexion ; `_dash = null` en cas d'exception fait sauter la déconnexion de `_heightChangedId` au destroy | Déconnecter avant de nuller ; ordonner le teardown pour que `_dash` survive jusqu'aux déconnexions |

---

## screenshotPatch.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | SHOT-1 | 562-571 | 🟠 | Le `close()` patché perd l'argument `instantly` (le shell 50 appelle `close(true)` sur 4 chemins, dont monitors-changed pendant que l'UI est ouverte) → fermeture animée sur données de moniteurs périmées | `Main.screenshotUI.close = function (...args) { …; return _originalClose(...args); }` |
| ☐ | SHOT-2 | 536-541, 42-57 | 🟠 | `Main.layoutManager.primaryIndex` muté globalement pendant l'UI ; la restauration ne vérifie que les bornes → après un hotplug pendant l'UI, un index périmé « encore valide » écrase le vrai primary (panneau/struts sur le mauvais écran) | Invalider la restauration sur monitors-changed, ou reconcevoir sans toucher `primaryIndex` |
| ☐ | SHOT-3 | 511-513, 587-590 | 🟡 | Unpatch asymétrique (wrapper `close` installé même si l'original manquait, jamais retiré) ; restore aveugle qui écrase le wrapper d'une autre extension ; propriété *own* permanente au lieu de `delete` | Vérifier que le wrapper courant est le nôtre avant de restaurer ; `delete` si l'original venait du prototype |
| ☐ | SHOT-4 | 86-165, 23, 69-71, 11, 14 | 🟡 | Code mort : `_forwardClickToToolbar` utilise `Clutter.Event.new()`/`set_coords()` supprimés (mutter ≥ 46), `_stageEventId` déconnecté mais jamais assigné, imports `Meta`/`Gio` inutilisés | Supprimer |
| ☐ | SHOT-5 | 285-349 vs 376-500 | 🟡 | Handlers par clone inaccessibles (l'overlay ajouté en dernier gagne toujours le pick ; `set_z_position` ne change pas l'ordre de pick) → double logique divergente | Supprimer le chemin mort (clones invisibles + handlers directs) |

---

## prefs.js / mmPanelConstants.js / common.js

| Statut | ID | Lignes | Sévérité | Problème | Correctif |
|--------|----|--------|----------|----------|-----------|
| ☐ | PREF-1 | prefs.js:181 | 🟡 | `new Gio.Settings({ schema: … })` déprécié | `schema_id` |
| ☐ | PREF-2 | prefs.js:92, 132, 139-149, 53 | 🟡 | `ComboBoxText`/`ColorButton` dépréciés GTK 4.10 ; le bouton couleur ne suit pas les changements externes du réglage ; `_monitors` inutilisé | Moderniser (Gtk.DropDown/ColorDialogButton), binder la couleur, nettoyer |
| ☐ | CONST-1 | mmPanelConstants.js:39 | 🟡 | `'mmPanel' in Main` toujours faux (namespace ESM figé) — branche morte trompeuse | Supprimer la branche, garder `_mmPanelArrayRef` |
| ☐ | COM-1 | common.js:40-56 | 🟡 | `copyClass` ne copie que les propriétés *own* du prototype source — limitation à documenter (erreurs « method undefined » confuses) | Commentaire d'avertissement, ou copie de la chaîne de prototypes |

---

## Bilan

| Sévérité | Nombre |
|----------|--------|
| 🔴 Critique | 6 (EXT-1, SIC-1, MIR-1, OVR-1, OVR-2, CAL-1) |
| 🟠 Majeur | 17 |
| 🟡 Mineur | ~30 |

Points sains vérifiés : `vfunc_allocate` du panneau (mmpanel.js:681-740 — contrat Clutter respecté, math de répartition sans inversion), différé d'allocation de mmlayout.js, symétrie save/restore du clipping du panneau principal (extension.js:126-158), monkey-patches `_updateHotCorners` et `_syncWorkspacesActualGeometry` correctement restaurés, timers trackés retirés au teardown.
