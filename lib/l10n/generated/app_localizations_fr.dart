// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'MediaVore';

  @override
  String get appLoading => 'Chargement de MediaVore...';

  @override
  String get appStartupFailedTitle => 'MediaVore n\'a pas pu démarrer';

  @override
  String get appStartupFailedMessage =>
      'Une erreur est survenue lors du chargement de vos données. Veuillez réessayer.';

  @override
  String get appStartupTechnicalDetails => 'Détails techniques';

  @override
  String get commonCancel => 'Annuler';

  @override
  String get commonSave => 'Enregistrer';

  @override
  String get commonImport => 'Importer';

  @override
  String get navDiscover => 'Découvrir';

  @override
  String get navHistory => 'Historique';

  @override
  String get emptyStateSearchAction => 'Chercher un film ou une série';

  @override
  String get importListTitle => 'Importer une liste';

  @override
  String importListMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vous allez importer une liste de $count éléments.',
      one: 'Vous allez importer une liste de 1 élément.',
    );
    return '$_temp0';
  }

  @override
  String get importListNameLabel => 'Nom de la liste';

  @override
  String get importListNameHint => 'Saisissez un nom';

  @override
  String get tmdbOnboardingTitle => 'Connexion à TMDB';

  @override
  String get tmdbOnboardingWhy =>
      'MediaVore récupère les affiches, résumés et dates de sortie sur The Movie Database (TMDB), une base de données collaborative. Une clé d\'API est un identifiant personnel et gratuit qui permet à l\'app d\'interroger TMDB en votre nom ; elle reste uniquement sur cet appareil.';

  @override
  String get tmdbHelpHowToGet =>
      'Comment obtenir une clé (gratuit, environ 5 min)';

  @override
  String get tmdbHelpStep1 =>
      'Créez un compte gratuit sur themoviedb.org et validez-le avec le lien reçu par e-mail.';

  @override
  String get tmdbHelpOpenSignup => 'Créer un compte TMDB';

  @override
  String get tmdbHelpStep2 =>
      'Une fois connecté, ouvrez Paramètres › API et demandez une clé de type « Developer ».';

  @override
  String get tmdbOnboardingOpenTmdb => 'Ouvrir la page API de TMDB';

  @override
  String get tmdbHelpStep3 =>
      'Acceptez les conditions et remplissez le formulaire : usage personnel, nom de l\'application « MediaVore » ; pour l\'URL, l\'adresse du projet sur GitHub convient.';

  @override
  String get tmdbHelpStep4 =>
      'Copiez le « Jeton d\'accès en lecture à l\'API » (recommandé) ou la « Clé d\'API », puis collez-le ci-dessous.';

  @override
  String get tmdbHelpPasteHere => 'Votre clé ou jeton :';

  @override
  String tmdbCredentialLinkCopied(String url) {
    return 'Impossible d\'ouvrir le navigateur. Lien copié : $url';
  }

  @override
  String get tmdbCredentialHint => 'Clé d\'API TMDB v3 ou jeton de lecture v4';

  @override
  String get tmdbCredentialPaste => 'Coller';

  @override
  String get tmdbCredentialShow => 'Afficher';

  @override
  String get tmdbCredentialHide => 'Masquer';

  @override
  String get tmdbCredentialVerifyAndSave => 'Vérifier et enregistrer';

  @override
  String get tmdbCredentialVerifying => 'Vérification auprès de TMDB…';

  @override
  String get tmdbCredentialSaved => 'Clé TMDB vérifiée et enregistrée.';

  @override
  String get tmdbCredentialInvalid =>
      'TMDB a refusé cette clé. Vérifiez que vous avez copié la clé d\'API ou le jeton de lecture en entier.';

  @override
  String tmdbCredentialCheckFailed(String reason) {
    return 'La clé n\'a pas pu être vérifiée : $reason';
  }

  @override
  String get tmdbCredentialSaveAnyway => 'Enregistrer sans vérifier';

  @override
  String get tmdbCredentialRemove => 'Supprimer la clé';

  @override
  String get tmdbCredentialLater =>
      'Vous pourrez définir votre clé d\'API plus tard dans Moi › Identifiant d\'API TMDB.';

  @override
  String get tmdbCredentialSkip => 'Plus tard';

  @override
  String get achievementUnlocked => 'Succès débloqué !';

  @override
  String get searchErrorMissingApiKey =>
      'Ajoutez votre clé d\'API TMDB dans les paramètres pour rechercher et découvrir des contenus.';

  @override
  String get searchErrorInvalidApiKey =>
      'Votre clé d\'API TMDB a été refusée. Vérifiez-la dans les paramètres.';

  @override
  String get searchErrorOffline =>
      'Vous êtes hors ligne. Vérifiez votre connexion et réessayez.';

  @override
  String get searchErrorServer =>
      'TMDB est indisponible pour le moment. Réessayez plus tard.';

  @override
  String get searchErrorUnknown =>
      'Une erreur est survenue lors du chargement des résultats.';

  @override
  String get shareLinkNothingToImport =>
      'Ce lien de partage ne contient aucun film ni série à importer.';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get settingsSectionAppearance => 'Apparence';

  @override
  String get settingsLanguage => 'Langue';

  @override
  String get settingsLanguageSystem => 'Système';

  @override
  String get settingsThemeMode => 'Mode du thème';

  @override
  String get settingsThemeModeSystem => 'Système';

  @override
  String get settingsThemeModeLight => 'Clair';

  @override
  String get settingsThemeModeDark => 'Sombre';

  @override
  String get settingsLightTheme => 'Thème clair';

  @override
  String get settingsDarkTheme => 'Thème sombre';

  @override
  String get paletteNamePaper => 'Papier';

  @override
  String get paletteNameSand => 'Sable';

  @override
  String get paletteNameMist => 'Brume';

  @override
  String get paletteNameInk => 'Encre';

  @override
  String get paletteNameNight => 'Nuit';

  @override
  String get paletteNameOled => 'Noir OLED';

  @override
  String get paletteNameClassicLight => 'Clair classique';

  @override
  String get paletteNameParchment => 'Parchemin';

  @override
  String get paletteNameMint => 'Menthe';

  @override
  String get paletteNameSolarizedLight => 'Solarized clair';

  @override
  String get paletteNamePinky => 'Rosé';

  @override
  String get paletteNameClassicDark => 'Sombre classique';

  @override
  String get paletteNameSlate => 'Ardoise';

  @override
  String get paletteNameMidnight => 'Minuit';

  @override
  String get paletteNameEspresso => 'Expresso';

  @override
  String get profileTitle => 'Moi';

  @override
  String get profileAchievements => 'Succès';

  @override
  String get profileSettings => 'Paramètres';

  @override
  String get profileSettingsSubtitle => 'Apparence, affichage et préférences.';

  @override
  String get settingsHideNonReleased => 'Masquer les contenus non sortis';

  @override
  String get settingsHideNonReleasedSubtitle =>
      'N\'afficher que les films et épisodes déjà diffusés.';

  @override
  String get settingsStorage => 'Stockage et données';

  @override
  String get settingsStorageSubtitle =>
      'Gérer le cache, les exports et la base de l\'historique.';

  @override
  String get settingsTmdbCredential => 'Identifiant d\'API TMDB';

  @override
  String get settingsGoogleBooksCredential => 'Identifiant d\'API Google Books';

  @override
  String get settingsNotSet => 'Non défini';

  @override
  String get settingsSectionAbout => 'À propos';

  @override
  String get settingsAboutDescription =>
      'Une application simple de suivi de films et séries, basée sur TMDB.';

  @override
  String get dataSectionCache => 'Gestion du cache';

  @override
  String get dataCacheSize => 'Taille du cache';

  @override
  String get dataCleanupCache => 'Nettoyer le cache';

  @override
  String get dataCleanupCacheSubtitle =>
      'Supprimer les anciens résultats de recherche et détails inutilisés.';

  @override
  String get dataCleanupCacheMessage =>
      'Les résultats de recherche et détails de plus de 60 jours absents de vos listes seront supprimés.';

  @override
  String get dataFillCache => 'Remplir le cache';

  @override
  String get dataFillCacheSubtitle =>
      'Mettre en cache tous les éléments de vos listes et de l\'historique récent pour un usage hors ligne.';

  @override
  String dataCachingTitles(int done, int total) {
    return 'Mise en cache des titres : $done / $total';
  }

  @override
  String get dataWipeCache => 'Vider tout le cache';

  @override
  String get dataWipeCacheSubtitle => 'Supprimer tout le contenu du cache.';

  @override
  String get dataWipeCacheMessage =>
      'TOUTES les affiches et tous les détails en cache seront supprimés. Une connexion internet sera nécessaire pour les revoir.';

  @override
  String get dataSectionData => 'Gestion des données';

  @override
  String get dataSeenDbSize => 'Taille de la base des vus';

  @override
  String get dataRefetchRuntimes => 'Récupérer les données manquantes';

  @override
  String get dataRefetchRuntimesSubtitle =>
      'Récupérer les durées et genres manquants de votre historique.';

  @override
  String get dataRefetchTitle => 'Récupérer les données';

  @override
  String get dataRefetchMessage =>
      'Votre historique sera analysé et les durées ou genres manquants seront récupérés depuis TMDb. Cela peut prendre un moment.';

  @override
  String get dataRefetchDone => 'Données manquantes récupérées.';

  @override
  String dataRefetchFailed(String reason) {
    return 'Impossible de récupérer les données manquantes : $reason';
  }

  @override
  String get dataExportAll => 'Exporter toutes les données';

  @override
  String get dataExportAllSubtitle =>
      'Exporter vus, favoris, notifications et listes dans un seul fichier MDV.';

  @override
  String get dataSaveToDevice => 'Enregistrer sur l\'appareil';

  @override
  String get dataShareViaSystem => 'Partager';

  @override
  String get dataExportShareText => 'Export MediaVore';

  @override
  String get dataImportAll => 'Importer toutes les données';

  @override
  String get dataImportAllSubtitle =>
      'Importer vus, favoris, notifications et listes depuis un export MDV ou ZIP.';

  @override
  String get dataPopulateQuickAdd =>
      'Remplir l\'ajout rapide depuis l\'historique';

  @override
  String get dataPopulateQuickAddSubtitle =>
      'Calculer les prochains épisodes à partir de votre historique et les ajouter à l\'ajout rapide.';

  @override
  String get dataPopulateQuickAddTitle => 'Remplir l\'ajout rapide';

  @override
  String get dataPopulateQuickAddMessage =>
      'Les prochains épisodes non vus de vos séries seront calculés et ajoutés à l\'ajout rapide. Continuer ?';

  @override
  String get dataPopulateQuickAddDone =>
      'Ajout rapide rempli depuis l\'historique.';

  @override
  String get dataSectionAchievements => 'Données des succès';

  @override
  String get dataClearAchievements => 'Effacer la base des succès';

  @override
  String get dataClearAchievementsSubtitle =>
      'Supprimer toutes les étapes de succès enregistrées.';

  @override
  String get dataClearAchievementsTitle => 'Effacer les succès ?';

  @override
  String get dataClearAchievementsMessage =>
      'Toutes les dates de succès enregistrées seront supprimées de la base. Les succès calculés à partir de votre historique réapparaîtront automatiquement.';

  @override
  String get dataClearAchievementsDone => 'Base des succès effacée.';

  @override
  String get dataSectionDebug => 'Débogage';

  @override
  String get dataNotificationDebug => 'Débogage du centre de notifications';

  @override
  String get dataNotificationDebugSubtitle =>
      'Afficher les éléments masqués du centre de notifications et la raison de leur omission.';

  @override
  String get commonProcessing => 'Traitement...';

  @override
  String get dataExporting => 'Exportation des données…';

  @override
  String get dataReadingBackup => 'Lecture de la sauvegarde…';

  @override
  String get dataSaveExportDialog => 'Enregistrer l\'export';

  @override
  String get dataFileSaved => 'Fichier enregistré';

  @override
  String dataSaveFailed(String error) {
    return 'Échec de l\'enregistrement : $error. Essayez plutôt « Partager ».';
  }

  @override
  String get dataInvalidFile =>
      'Sélectionnez un fichier d\'export .mdv ou .zip valide.';

  @override
  String get dataImportPreviewTitle => 'Aperçu de l\'import';

  @override
  String dataImportPreviewMessage(
    int seen,
    int likes,
    int notifications,
    int lists,
    int books,
    String warnings,
  ) {
    return 'Ce fichier contient :\nVus : $seen\nFavoris : $likes\nNotifications : $notifications\nListes : $lists\nLivres : $books\n$warnings\nChoisissez comment appliquer ces données à votre profil.';
  }

  @override
  String dataImportSkippedRows(int count) {
    return '$count ligne(s) invalide(s) seront ignorée(s) :';
  }

  @override
  String get dataImportedAppended => 'Importé (ajouté)';

  @override
  String get dataAppend => 'Ajouter';

  @override
  String get dataImportedMerged => 'Importé (fusionné)';

  @override
  String get dataMerge => 'Fusionner';

  @override
  String get dataImportedReplaced => 'Importé (remplacé)';

  @override
  String get dataReplace => 'Remplacer';

  @override
  String get dataImportFailed =>
      'Échec de l\'import : format de fichier invalide';

  @override
  String dataImportFailedReason(String reason) {
    return 'Échec de l\'import : $reason';
  }

  @override
  String get dataReplaceTitle => 'DANGER : remplacer l\'historique';

  @override
  String get dataReplaceMessage =>
      'Tout votre historique actuel sera supprimé et remplacé par les données du fichier. Cette action est irréversible. Êtes-vous vraiment sûr ?';

  @override
  String get dataReplaceConfirm => 'Oui, tout remplacer';

  @override
  String get commonProceed => 'Continuer';

  @override
  String get listsDisplayOptions => 'Options d\'affichage';

  @override
  String get listsSharingImporting => 'Partage et import';

  @override
  String get listsScanQr => 'Scanner un QR code';

  @override
  String get listsImportViaLink => 'Importer via un lien';

  @override
  String get listsShareWebLink => 'Partager un lien web (WhatsApp/SMS)';

  @override
  String listsShareLinkMessage(String list, String link) {
    return 'Découvre ma liste $list sur MediaVore : $link';
  }

  @override
  String listsQrShareMessage(String list) {
    return 'Scanne ce QR code pour importer ma liste $list sur MediaVore';
  }

  @override
  String listsQrShareError(String error) {
    return 'Erreur lors du partage du QR code : $error';
  }

  @override
  String listsShareTitle(String list) {
    return 'Partager $list';
  }

  @override
  String get listsQrCaption => 'Partage de liste MediaVore';

  @override
  String get listsQrHint =>
      'Scannez ce code avec un autre téléphone pour importer la liste.';

  @override
  String get listsShareQrImage => 'Partager l\'image du QR code';

  @override
  String get commonClose => 'Fermer';

  @override
  String get listsScanTitle => 'Scanner une liste MediaVore';

  @override
  String get listsScanHint =>
      'Pointez l\'appareil photo vers un QR code MediaVore';

  @override
  String get listsPasteLinkHint => 'Collez le lien partagé ici';

  @override
  String get listsShareLinkLabel => 'Lien de partage';

  @override
  String get listsInvalidLink => 'Format de lien invalide';

  @override
  String get listsConfirmImport => 'Confirmer l\'import';

  @override
  String get commonConfirm => 'Confirmer';

  @override
  String get listsSortOptions => 'Options de tri';

  @override
  String get listsMoreActions => 'Plus d\'actions';

  @override
  String get listsSortManual => 'Ordre manuel';

  @override
  String get listsSortManualHint =>
      'Glissez-déposez les éléments pour les réordonner';

  @override
  String get listsSortReleaseDate => 'Date de sortie';

  @override
  String get listsSortReleaseDateHint => 'Trier par date de sortie';

  @override
  String get listsSortShuffle => 'Aléatoire';

  @override
  String get listsSortShuffleHint => 'Mélanger la liste';

  @override
  String get listsReverseOrder => 'Ordre inversé';

  @override
  String listsSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sélectionnés',
      one: '1 sélectionné',
      zero: '0 sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get listsWatchlist => 'À voir';

  @override
  String get listsEmpty => 'Aucun élément dans cette liste.';

  @override
  String get listsCreateNew => 'Créer une liste';

  @override
  String get listsNewList => 'Nouvelle liste';

  @override
  String get listsNewListMediaOnly =>
      'Une liste contient des films et des séries. Les livres sont rangés dans À lire, En cours et Lus.';

  @override
  String get listsNameHint => 'Nom de la liste';

  @override
  String get commonCreate => 'Créer';

  @override
  String get listsDeleteList => 'Supprimer la liste';

  @override
  String listsDeleteListMessage(String list) {
    return 'Voulez-vous vraiment supprimer « $list » ? Tous les éléments de cette liste seront aussi retirés.';
  }

  @override
  String get commonDelete => 'Supprimer';

  @override
  String mediaSeasonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saisons',
      one: '1 saison',
    );
    return '$_temp0';
  }

  @override
  String mediaRuntimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get seenRemoveLogTitle => 'Supprimer l\'entrée ?';

  @override
  String get seenRemoveLogMessage =>
      'Voulez-vous vraiment retirer ce visionnage de votre historique ?';

  @override
  String get commonRemove => 'Retirer';

  @override
  String get seenSortBy => 'Trier par';

  @override
  String get seenMediaType => 'Type de média';

  @override
  String get commonMovies => 'Films';

  @override
  String get commonTvShows => 'Séries';

  @override
  String get seenTitle => 'Historique';

  @override
  String get seenSearchHint => 'Rechercher dans l\'historique...';

  @override
  String get commonRefresh => 'Actualiser';

  @override
  String get seenEmpty => 'Rien de vu pour l\'instant.';

  @override
  String get seenEmptyHint =>
      'Marquez un film ou un épisode comme vu pour commencer votre historique.';

  @override
  String get seenNoMatches => 'Aucun résultat.';

  @override
  String get statsTitle => 'Statistiques';

  @override
  String get statsEmpty => 'Pas encore de données. À vos écrans !';

  @override
  String get statsToggleMetric => 'Changer d\'indicateur (entrées/durée)';

  @override
  String get statsAllTime => 'Tout';

  @override
  String get statsYear => 'Année';

  @override
  String get statsMonth => 'Mois';

  @override
  String get statsSelectYear => 'Choisir l\'année';

  @override
  String get statsSelectPeriod => 'Choisir la période';

  @override
  String get statsPreviousPeriod => 'Période précédente';

  @override
  String get statsNextPeriod => 'Période suivante';

  @override
  String get statsTotalWatchTime => 'Temps de visionnage total';

  @override
  String statsDuration(int days, int hours, int minutes) {
    return '$days j $hours h $minutes min';
  }

  @override
  String statsHallOfFame(String metric) {
    return 'Palmarès ($metric)';
  }

  @override
  String get statsMostWatchedMovie => 'Film le plus vu';

  @override
  String get statsMostWatchedSeries => 'Série la plus vue';

  @override
  String get statsMostWatchedEpisode => 'Épisode le plus vu';

  @override
  String get statsActivityLogs => 'Activité (entrées)';

  @override
  String get statsActivityMinutes => 'Activité (minutes)';

  @override
  String statsLogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entrées',
      one: '1 entrée',
      zero: '0 entrée',
    );
    return '$_temp0';
  }

  @override
  String statsHours(String hours) {
    return '$hours h';
  }

  @override
  String get statsNoActivity => 'Aucune activité';

  @override
  String statsTooltip(String label, int value, String unit) {
    return '$label\n$value $unit';
  }

  @override
  String statsMediaSplit(String metric) {
    return 'Films / séries ($metric)';
  }

  @override
  String statsTopGenres(String metric) {
    return 'Genres favoris (par $metric)';
  }

  @override
  String statsGenreValue(String value, String percent) {
    return '$value ($percent %)';
  }

  @override
  String get statsMetricLogs => 'entrées';

  @override
  String get statsMetricTime => 'durée';

  @override
  String get statsNoDataForPeriod =>
      'Aucune donnée de visionnage pour cette période';

  @override
  String get statsDecades => 'Par décennie de sortie';

  @override
  String get statsDecadeBefore1990 => 'Avant 1990';

  @override
  String get statsDecadeAfter2020 => '2020 et après';

  @override
  String statsAverageRating(String rating) {
    return '$rating ★';
  }

  @override
  String get statsSeriesProgression => 'Séries';

  @override
  String statsSeriesProgressCount(int watched, int total, String percent) {
    return '$watched / $total épisodes ($percent %)';
  }

  @override
  String statsSeriesWatchedEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
      zero: '0 épisode',
    );
    return '$_temp0';
  }

  @override
  String get statsListsAndDiscovery => 'Listes et découverte';

  @override
  String statsWatchlistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres à voir',
      one: '1 titre à voir',
      zero: '0 titre à voir',
    );
    return '$_temp0';
  }

  @override
  String statsCustomListsCount(int listsCount, int itemsCount) {
    String _temp0 = intl.Intl.pluralLogic(
      listsCount,
      locale: localeName,
      other: '$listsCount listes perso',
      one: '1 liste perso',
      zero: '0 liste perso',
    );
    return '$_temp0 ($itemsCount titres)';
  }

  @override
  String get statsFooterDatedHistory => 'Calculé sur l\'historique daté.';

  @override
  String statsMoviesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count films',
      one: '1 film',
      zero: '0 film',
    );
    return '$_temp0';
  }

  @override
  String statsEpisodesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
      zero: '0 épisode',
    );
    return '$_temp0';
  }

  @override
  String get genreAction => 'Action';

  @override
  String get genreAdventure => 'Aventure';

  @override
  String get genreAnimation => 'Animation';

  @override
  String get genreComedy => 'Comédie';

  @override
  String get genreCrime => 'Crime';

  @override
  String get genreDocumentary => 'Documentaire';

  @override
  String get genreDrama => 'Drame';

  @override
  String get genreFamily => 'Familial';

  @override
  String get genreFantasy => 'Fantastique';

  @override
  String get genreHistory => 'Histoire';

  @override
  String get genreHorror => 'Horreur';

  @override
  String get genreMusic => 'Musique';

  @override
  String get genreMystery => 'Mystère';

  @override
  String get genreRomance => 'Romance';

  @override
  String get genreSciFi => 'Science-fiction';

  @override
  String get genreTvMovie => 'Téléfilm';

  @override
  String get genreThriller => 'Thriller';

  @override
  String get genreWar => 'Guerre';

  @override
  String get genreWestern => 'Western';

  @override
  String get genreActionAdventure => 'Action et aventure';

  @override
  String get genreKids => 'Enfants';

  @override
  String get genreNews => 'Actualités';

  @override
  String get genreReality => 'Téléréalité';

  @override
  String get genreSciFiFantasy => 'Science-fiction et fantastique';

  @override
  String get genreSoap => 'Feuilleton';

  @override
  String get genreTalk => 'Talk-show';

  @override
  String get genreWarPolitics => 'Guerre et politique';

  @override
  String get discoveryFiltersTitle => 'Filtres de découverte';

  @override
  String get discoveryBoth => 'Les deux';

  @override
  String get discoveryGenres => 'Genres';

  @override
  String get commonRetry => 'Réessayer';

  @override
  String get discoveryTitle => 'Découvrir';

  @override
  String get discoveryClearFilters => 'Effacer les filtres';

  @override
  String get releaseEpisodeTba => 'Épisode — date à venir';

  @override
  String get releaseReturning => 'Renouvelée — nouvelle saison prévue';

  @override
  String get releasePlanned => 'Prévu — pas de date de sortie';

  @override
  String get notifNoReleases => 'Aucune sortie à venir ou récente.';

  @override
  String get notifNoReleasesHint =>
      'Les sorties des films et séries de votre liste À voir ou avec une alerte apparaissent ici.';

  @override
  String notifReleaseDate(String released, String date) {
    String _temp0 = intl.Intl.selectLogic(released, {
      'true': 'Sorti le',
      'other': 'Sortie le',
    });
    return '$_temp0 $date';
  }

  @override
  String get commonMarkAsSeen => 'Marquer comme vu';

  @override
  String get notifNoNextEpisodes => 'Aucun prochain épisode à suivre.';

  @override
  String get commonUnknown => 'Inconnu';

  @override
  String get commonUndo => 'Annuler';

  @override
  String get detailOfflineSeason =>
      'Impossible de charger les détails de la saison hors ligne.';

  @override
  String get detailNoHistoryToExport =>
      'Aucun historique à exporter pour ce titre.';

  @override
  String detailHistoryShareText(String title) {
    return 'Historique de visionnage de $title';
  }

  @override
  String get detailSaveHistoryDialog => 'Enregistrer l\'historique';

  @override
  String detailSaveFailed(String error) {
    return 'Échec de l\'enregistrement : $error';
  }

  @override
  String detailHistoryShareFailed(String error) {
    return 'Impossible de partager l\'historique : $error';
  }

  @override
  String get detailExportHistory => 'Exporter l\'historique de ce titre';

  @override
  String detailProgress(int seen, int total) {
    return 'Progression : $seen / $total épisodes vus';
  }

  @override
  String get detailOfflineMode => 'Mode hors ligne';

  @override
  String get detailOfflineMessage =>
      'Les informations détaillées ne sont pas disponibles sans internet.';

  @override
  String get commonTryAgain => 'Réessayer';

  @override
  String detailSeasonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saisons',
      one: '1 saison',
    );
    return '$_temp0';
  }

  @override
  String detailEpisodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return '$_temp0';
  }

  @override
  String get detailOverview => 'Synopsis';

  @override
  String get detailSeasons => 'Saisons';

  @override
  String detailSeasonName(int number) {
    return 'Saison $number';
  }

  @override
  String detailSeasonProgress(int seen, int total) {
    return '$seen / $total épisodes vus';
  }

  @override
  String get detailCast => 'Distribution';

  @override
  String get detailSimilar => 'Similaires';

  @override
  String get detailRecommendations => 'Recommandations';

  @override
  String get detailTrailers => 'Bandes-annonces';

  @override
  String get statusReleased => 'Sorti';

  @override
  String get statusReturning => 'Série renouvelée';

  @override
  String get statusEnded => 'Terminée';

  @override
  String get statusCanceled => 'Annulée';

  @override
  String get statusInProduction => 'En production';

  @override
  String get statusPostProduction => 'Post-production';

  @override
  String get statusPlanned => 'Prévu';

  @override
  String get statusRumored => 'Rumeur';

  @override
  String get statusPilot => 'Pilote';

  @override
  String get seenEpisodesSeenTitle => 'Épisodes vus';

  @override
  String get seenSeen => 'Vu';

  @override
  String seenEpisodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
      zero: '0 épisode',
    );
    return '$_temp0';
  }

  @override
  String get commonYes => 'Oui';

  @override
  String get commonNo => 'Non';

  @override
  String get seenClearHistory => 'Effacer l\'historique';

  @override
  String seenClearHistoryMessage(String title) {
    return 'Voulez-vous vraiment effacer tout l\'historique de « $title » ?';
  }

  @override
  String get seenClearAll => 'Tout effacer';

  @override
  String get seenAddViewing => 'Ajouter un visionnage';

  @override
  String get seenNoHistory => 'Aucun historique pour ce titre.';

  @override
  String get seenRemoveAllHistory => 'Supprimer tout l\'historique';

  @override
  String get seenUseCalendar => 'Utiliser le calendrier';

  @override
  String get seenTypeDate => 'Saisir la date';

  @override
  String get seenDateLabel => 'Date (JJ/MM/AAAA)';

  @override
  String get seenDateHint => '31/12/2023';

  @override
  String seenTimeLabel(String time) {
    return 'Heure : $time';
  }

  @override
  String get seenCancelCaps => 'ANNULER';

  @override
  String get seenInvalidDate => 'Saisissez une date valide (JJ/MM/AAAA)';

  @override
  String get seenLogViewing => 'ENREGISTRER';

  @override
  String get likeUnlike => 'Retirer des favoris';

  @override
  String get likeLike => 'Ajouter aux favoris';

  @override
  String get notifyDisable => 'Désactiver les notifications';

  @override
  String get notifyEnable => 'M\'avertir à la sortie';

  @override
  String get watchlistRemove => 'Retirer de la liste À voir';

  @override
  String get watchlistAdd => 'Ajouter à la liste À voir';

  @override
  String watchNext(int season, int episode) {
    return 'À suivre : S$season E$episode';
  }

  @override
  String actorLoadFailed(String error) {
    return 'Impossible de charger les détails de l\'acteur : $error';
  }

  @override
  String get actorBiography => 'Biographie';

  @override
  String get actorKnownFor => 'Connu pour';

  @override
  String get achievementsOverall => 'Progression globale';

  @override
  String get achievementsCategoryMovies => 'Films';

  @override
  String get achievementsCategoryTv => 'Séries';

  @override
  String get achievementsCategoryBooks => 'Livres';

  @override
  String get achievementsCategoryDiscovery => 'Découverte';

  @override
  String get achievementsCategoryTogether => 'Ensemble';

  @override
  String get achievementsCategoryRegularity => 'Régularité';

  @override
  String achievementsUnlockedCount(int unlocked, int total) {
    return 'Vous avez débloqué $unlocked badges sur $total';
  }

  @override
  String achievementsUnlockedOn(String date) {
    return 'Débloqué le $date';
  }

  @override
  String achievementsChallengesCompleted(int completed, int total) {
    return '$completed / $total défis terminés';
  }

  @override
  String achievementsLevelProgress(int unlocked, int total) {
    return 'Niveau $unlocked/$total';
  }

  @override
  String achievementsLevelTitle(int level, String title) {
    return 'Niveau $level · $title';
  }

  @override
  String achievementsNextLevel(String title, String progress) {
    return 'Suivant : $title · $progress';
  }

  @override
  String get achievementsAllLevelsCompleted => 'Tous les niveaux terminés';

  @override
  String watchTimeDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '1 jour',
    );
    return '$_temp0';
  }

  @override
  String watchTimeYears(num count, String value) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$value ans',
      one: '$value an',
    );
    return '$_temp0';
  }

  @override
  String achievementProgressDays(int current, int target) {
    String _temp0 = intl.Intl.pluralLogic(
      target,
      locale: localeName,
      other: 'jours',
      one: 'jour',
    );
    return '$current/$target $_temp0';
  }

  @override
  String get achievementsHiddenMask => '???';

  @override
  String achievementLevelUnlocked(int level) {
    return 'Niveau $level débloqué !';
  }

  @override
  String achievementsGroupedUnlockedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vous avez débloqué $count succès !',
      one: '1 succès débloqué !',
    );
    return '$_temp0';
  }

  @override
  String get achievementsGroupedUnlockedSubtitle => 'Appuyez pour les voir.';

  @override
  String get progressImportingAll => 'Import de toutes les données...';

  @override
  String get progressDone => 'Terminé !';

  @override
  String progressError(String error) {
    return 'Erreur : $error';
  }

  @override
  String get progressRefetchingRuntimes =>
      'Récupération des durées manquantes...';

  @override
  String progressRefetchingItem(String title) {
    return 'Récupération de $title...';
  }

  @override
  String progressProcessingItem(String title) {
    return 'Traitement de $title...';
  }

  @override
  String get progressSavingEntries => 'Enregistrement des entrées...';

  @override
  String get progressImportComplete => 'Import terminé';

  @override
  String get progressReloadingCache =>
      'Rechargement du cache après l\'import...';

  @override
  String get mediaKindMovie => 'Film';

  @override
  String get mediaKindSeries => 'Série';

  @override
  String get mediaKindBook => 'Livre';

  @override
  String get swiperTitle => 'Swiper';

  @override
  String get swiperAddTo => 'Ajouter à';

  @override
  String get swiperDiscard => 'Écarter';

  @override
  String get swiperAdd => 'Ajouter';

  @override
  String get swiperUndo => 'Annuler';

  @override
  String get swiperEmptyTitle => 'Plus de films';

  @override
  String get swiperEmptyMessage =>
      'Vous avez passé en revue tous les films disponibles pour le moment.';

  @override
  String swiperSessionStats(int added, int seen, int discarded) {
    return '$added ajoutés · $seen vus · $discarded écartés';
  }

  @override
  String get swiperSettingTitle => 'Mode Swipe dans Découvrir';

  @override
  String get swiperSettingSubtitle =>
      'Afficher le mode Swipe pour découvrir des films carte par carte';

  @override
  String swiperSagaBadge(int count) {
    return 'Saga ($count films)';
  }

  @override
  String get commonSeeAll => 'Tout voir';

  @override
  String get offlineBannerTitle => 'Hors ligne';

  @override
  String get posterInProgress => 'En cours';

  @override
  String get posterLiked => 'Aimé';

  @override
  String posterRating(String rating) {
    return 'Note $rating';
  }

  @override
  String get navHome => 'Accueil';

  @override
  String get navLibrary => 'Bibliothèque';

  @override
  String get navTogether => 'Ensemble';

  @override
  String get navMe => 'Moi';

  @override
  String get librarySectionLists => 'Listes';

  @override
  String get libraryMediaListsTitle => 'Films et séries';

  @override
  String get homeTitle => 'Ce soir';

  @override
  String get homeOfflineMessage =>
      'les sorties seront actualisées au retour du réseau.';

  @override
  String get homeResume => 'Reprendre';

  @override
  String homeEpisodeCode(int season, int episode) {
    return 'S$season É$episode';
  }

  @override
  String homeNextEpisode(String episode) {
    return 'Prochain : $episode';
  }

  @override
  String homeMarkEpisodeSeen(String episode, String title) {
    return 'Marquer $episode de $title comme vu';
  }

  @override
  String homeEpisodeSeenMessage(String episode, String title) {
    return '$episode vu · $title';
  }

  @override
  String get homeTonightTitle => 'À voir ce soir';

  @override
  String get homeTonightOtherIdea => 'Autre idée';

  @override
  String homeTonightSource(String list, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres pas encore vus',
      one: '1 titre pas encore vu',
    );
    return 'Depuis votre liste « $list » · $_temp0';
  }

  @override
  String get homeChooseTogether => 'Choisir à plusieurs';

  @override
  String get homeChooseTogetherSubtitle => 'Comparez vos listes et votez';

  @override
  String get homeEmptyTitle => 'Rien de prévu ce soir.';

  @override
  String homeEmptyMessage(String list) {
    return 'Ajoutez des films ou des séries à votre liste « $list » pour les retrouver ici.';
  }

  @override
  String get homeEmptyAction => 'Découvrir des titres';

  @override
  String homeAlsoInProgress(int count) {
    return 'Aussi en cours · $count';
  }

  @override
  String homeSeeAllCount(int count) {
    return 'Tout voir ($count)';
  }

  @override
  String get homeRecentAreInResume =>
      'Les plus récents sont dans « Reprendre ».';

  @override
  String homeFilterAll(int count) {
    return 'Tout · $count';
  }

  @override
  String homeFilterSeries(int count) {
    return 'Séries · $count';
  }

  @override
  String homeFilterBooks(int count) {
    return 'Livres · $count';
  }

  @override
  String homeMoreInProgress(int count) {
    return '$count de plus, tout voir';
  }

  @override
  String homePausedTitle(int count) {
    return '$count en pause';
  }

  @override
  String homePausedSubtitle(int days) {
    return 'Sans activité depuis plus de $days jours';
  }

  @override
  String get homeAgoToday => 'aujourd\'hui';

  @override
  String get homeAgoYesterday => 'hier';

  @override
  String homeAgoDays(int count) {
    return 'il y a $count j';
  }

  @override
  String homeAgoWeeks(int count) {
    return 'il y a $count sem.';
  }

  @override
  String homeAgoMonths(int count) {
    return 'il y a $count mois';
  }

  @override
  String get homeConnectTmdbTitle => 'Connecter TMDB';

  @override
  String get homeConnectTmdbMessage =>
      'MediaVore récupère les affiches, les dates de sortie et les nouveaux épisodes sur TMDB. Il faut une clé personnelle, gratuite.';

  @override
  String get homeConnectTmdbAction => 'Connexion à TMDB';

  @override
  String get discoverModeExplore => 'Explorer';

  @override
  String get discoverModeSwipe => 'Swiper';

  @override
  String get discoverSearchHintWithBooks => 'Films, séries, livres';

  @override
  String get discoverSearchLabel => 'Rechercher';

  @override
  String get discoverSearchClear => 'Effacer la recherche';

  @override
  String get discoverTypeAll => 'Tout';

  @override
  String get discoverTypeFilms => 'Films';

  @override
  String get discoverTypeSeries => 'Séries';

  @override
  String get discoverTypeBooks => 'Livres';

  @override
  String get discoverTrendingWeek => 'Tendances de la semaine';

  @override
  String get discoverResults => 'Résultats';

  @override
  String discoverResultsCount(int count) {
    return 'Résultats · $count';
  }

  @override
  String get discoverNoResults => 'Aucun résultat avec ces filtres.';

  @override
  String discoverNoResultsFor(String query) {
    return 'Aucun résultat pour « $query ».';
  }

  @override
  String get discoverOfflineMessage =>
      'vérifiez votre connexion et réessayez. Vos listes et votre historique restent disponibles.';

  @override
  String get discoverPeopleSection => 'Personnes';

  @override
  String discoverBecauseYouLiked(String title) {
    return 'Parce que vous avez aimé $title';
  }

  @override
  String discoverBecauseYouWatched(String title) {
    return 'Parce que vous regardez $title';
  }

  @override
  String get discoverConnectTmdb => 'Connexion à TMDB';

  @override
  String get discoverScrollToTop => 'Revenir en haut';

  @override
  String get libraryTypeAll => 'Tout';

  @override
  String libraryTypeChip(String label, int count) {
    return '$label · $count';
  }

  @override
  String libraryListRowLabel(String name, int count, int films, int series) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments',
      one: '1 élément',
      zero: 'aucun élément',
    );
    String _temp1 = intl.Intl.pluralLogic(
      films,
      locale: localeName,
      other: '$films films',
      one: '1 film',
      zero: 'aucun film',
    );
    String _temp2 = intl.Intl.pluralLogic(
      series,
      locale: localeName,
      other: '$series séries',
      one: '1 série',
      zero: 'aucune série',
    );
    return '$name, $_temp0, $_temp1, $_temp2';
  }

  @override
  String libraryListImported(String name) {
    return 'Liste « $name » ajoutée';
  }

  @override
  String libraryListNameTaken(String name) {
    return 'Une liste nommée « $name » existe déjà';
  }

  @override
  String get listsImportNameTakenTitle => 'Une liste porte déjà ce nom';

  @override
  String listsImportNameTakenMessage(String name) {
    return 'Les éléments seront ajoutés à la liste existante « $name », ou importés dans une nouvelle liste.';
  }

  @override
  String listsImportMergeInto(String name) {
    return 'Fusionner dans « $name »';
  }

  @override
  String get listsImportCreateNew => 'Créer une nouvelle liste';

  @override
  String profileActiveDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours actifs sur les 30 derniers',
      one: '1 jour actif sur les 30 derniers',
      zero: 'Aucun jour actif sur les 30 derniers',
    );
    return '$_temp0';
  }

  @override
  String get profileMoviesWatched => 'Films vus';

  @override
  String get profileEpisodesAndScreen => 'Épisodes et écran';

  @override
  String profileScreenTime(int hours) {
    return '$hours h d\'écran';
  }

  @override
  String get profileAllStats => 'Toutes les statistiques';

  @override
  String profileAchievementsSeeAll(int unlocked, int total) {
    return 'Tout voir · $unlocked sur $total';
  }

  @override
  String get profileUnlocked => 'Débloqué';

  @override
  String get listsIncomingSharedTitle => 'Liste partagée reçue';

  @override
  String listsIncomingSharedMessage(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres',
      one: '1 titre',
    );
    return 'La liste partagée « $name » contient $_temp0. Que souhaitez-vous faire ?';
  }

  @override
  String get listsCompareWithMine => 'Comparer avec une de mes listes';

  @override
  String get listsImportOptionTitle => 'Importer dans ma bibliothèque';

  @override
  String get listsCompareTitle => 'Intersection de listes';

  @override
  String listsCompareCommonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres en commun',
      one: '1 titre en commun',
      zero: 'Aucun titre en commun',
    );
    return '$_temp0';
  }

  @override
  String get listsCompareHideSeen => 'Masquer mes vus';

  @override
  String get listsCompareEmptyTitle => 'Aucun titre en commun';

  @override
  String listsCompareEmptyMessage(String otherList, String myList) {
    return 'Aucun film ou série ne figure à la fois dans « $otherList » et « $myList ».';
  }

  @override
  String listsCompareSaveAsList(int count) {
    return 'Créer une liste ($count)';
  }

  @override
  String get listsCompareSaveAsListSuccess => 'Liste créée avec succès !';

  @override
  String get listsCompareShareIntersection => 'Partager la sélection commune';

  @override
  String listsCompareDefaultIntersectionName(String name) {
    return 'En commun avec $name';
  }

  @override
  String get mediaTypeMovie => 'Film';

  @override
  String get mediaTypeTv => 'Série';

  @override
  String detailEpisodeRuntime(int minutes) {
    return '~$minutes min';
  }

  @override
  String detailSeenTimes(int count) {
    return 'Vu $count fois';
  }

  @override
  String get detailSeriesFinished => 'Terminée';

  @override
  String get rewatchSeriesAction => 'Revoir la série';

  @override
  String rewatchStartedMessage(String cycle) {
    return '${cycle}e visionnage commencé · les précédents sont conservés';
  }

  @override
  String episodeAlreadySeenOn(String date) {
    return 'Déjà vu le $date';
  }

  @override
  String detailSeriesRewatching(String cycle, int season, int episode) {
    return '${cycle}e visionnage · Prochain : S$season É$episode';
  }

  @override
  String detailSeriesWatchedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vue $count fois',
      one: 'Vue 1 fois',
    );
    return '$_temp0';
  }

  @override
  String get seriesEarlyReleaseTitle => 'Épisodes disponibles en avance';

  @override
  String seriesEarlyReleaseValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count j d\'avance',
      one: '1 j d\'avance',
    );
    return '$_temp0';
  }

  @override
  String get seriesEarlyReleaseOff => 'Désactivé';

  @override
  String get seriesEarlyReleaseDescription =>
      'Les épisodes de cette série comptent comme disponibles avant leur date de diffusion TMDB, et apparaissent donc en avance (pratique pour les feuilletons).';

  @override
  String get seriesEarlyReleaseEnableLabel =>
      'Compter les épisodes comme disponibles en avance';

  @override
  String get seriesEarlyReleaseDaysLabel => 'Jours avant la diffusion';

  @override
  String get seriesEarlyReleaseFewerDays => 'Moins de jours';

  @override
  String get seriesEarlyReleaseMoreDays => 'Plus de jours';

  @override
  String get detailMoreActions => 'Plus d\'actions';

  @override
  String get detailShare => 'Partager';

  @override
  String get detailShareHint => 'Lien vers la fiche';

  @override
  String detailAddToList(String name) {
    return 'Ajouter à « $name »';
  }

  @override
  String detailInListRemove(String name) {
    return 'Dans « $name », toucher pour retirer';
  }

  @override
  String get detailChooseList => 'Choisir une liste';

  @override
  String detailChooseListOthers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Choisir une autre liste (dans $count autres)',
      one: 'Choisir une autre liste (dans 1 autre)',
      zero: 'Choisir une autre liste',
    );
    return '$_temp0';
  }

  @override
  String detailAddedToList(String name) {
    return 'Ajouté à « $name »';
  }

  @override
  String detailRemovedFromList(String name) {
    return 'Retiré de « $name »';
  }

  @override
  String get detailReadMore => 'Lire la suite';

  @override
  String get detailReadLess => 'Réduire';

  @override
  String get detailInfos => 'Infos';

  @override
  String get detailInfoDirection => 'Réalisation';

  @override
  String get detailInfoCreation => 'Création';

  @override
  String get detailOriginalTitle => 'Titre original';

  @override
  String get detailCountry => 'Pays';

  @override
  String get detailLanguage => 'Langue';

  @override
  String detailCountryName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'US': 'États-Unis',
      'GB': 'Royaume-Uni',
      'FR': 'France',
      'DE': 'Allemagne',
      'IT': 'Italie',
      'ES': 'Espagne',
      'CA': 'Canada',
      'JP': 'Japon',
      'KR': 'Corée du Sud',
      'CN': 'Chine',
      'HK': 'Hong Kong',
      'TW': 'Taïwan',
      'IN': 'Inde',
      'AU': 'Australie',
      'NZ': 'Nouvelle-Zélande',
      'BE': 'Belgique',
      'CH': 'Suisse',
      'NL': 'Pays-Bas',
      'SE': 'Suède',
      'NO': 'Norvège',
      'DK': 'Danemark',
      'FI': 'Finlande',
      'IS': 'Islande',
      'IE': 'Irlande',
      'PT': 'Portugal',
      'BR': 'Brésil',
      'MX': 'Mexique',
      'AR': 'Argentine',
      'CL': 'Chili',
      'CO': 'Colombie',
      'RU': 'Russie',
      'PL': 'Pologne',
      'CZ': 'Tchéquie',
      'AT': 'Autriche',
      'HU': 'Hongrie',
      'GR': 'Grèce',
      'TR': 'Turquie',
      'IL': 'Israël',
      'IR': 'Iran',
      'EG': 'Égypte',
      'ZA': 'Afrique du Sud',
      'TH': 'Thaïlande',
      'ID': 'Indonésie',
      'PH': 'Philippines',
      'UA': 'Ukraine',
      'RO': 'Roumanie',
      'LU': 'Luxembourg',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String detailLanguageName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'en': 'Anglais',
      'fr': 'Français',
      'de': 'Allemand',
      'it': 'Italien',
      'es': 'Espagnol',
      'pt': 'Portugais',
      'ja': 'Japonais',
      'ko': 'Coréen',
      'zh': 'Chinois',
      'cn': 'Cantonais',
      'hi': 'Hindi',
      'ru': 'Russe',
      'sv': 'Suédois',
      'no': 'Norvégien',
      'da': 'Danois',
      'fi': 'Finnois',
      'nl': 'Néerlandais',
      'pl': 'Polonais',
      'tr': 'Turc',
      'ar': 'Arabe',
      'he': 'Hébreu',
      'fa': 'Persan',
      'th': 'Thaï',
      'id': 'Indonésien',
      'el': 'Grec',
      'cs': 'Tchèque',
      'hu': 'Hongrois',
      'ro': 'Roumain',
      'uk': 'Ukrainien',
      'is': 'Islandais',
      'ta': 'Tamoul',
      'te': 'Télougou',
      'tl': 'Tagalog',
      'xx': 'Sans dialogue',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String detailInYourLists(String lists) {
    return 'Dans vos listes : $lists';
  }

  @override
  String detailRating(String rating) {
    return '$rating sur 10 sur TMDB';
  }

  @override
  String inProgressTitle(int count) {
    return 'En cours · $count';
  }

  @override
  String inProgressPausedChip(int count) {
    return 'En pause · $count';
  }

  @override
  String get inProgressSortRecent => 'Récents';

  @override
  String get inProgressSortAlmostDone => 'Presque finis';

  @override
  String get inProgressSortAlphabetical => 'A–Z';

  @override
  String get inProgressEmptyFiltered =>
      'Aucun titre ne correspond à ces filtres.';

  @override
  String inProgressMoreActions(String title) {
    return 'Autres actions pour $title';
  }

  @override
  String get inProgressRemoveFromQuickAdd => 'Retirer de l\'ajout rapide';

  @override
  String get inProgressRemoveFromQuickAddSubtitle =>
      'La série n\'apparaîtra plus dans En cours';

  @override
  String get inProgressOpenDetails => 'Ouvrir la fiche';

  @override
  String get inProgressRemovedMessage => 'Série retirée de l\'ajout rapide';

  @override
  String inProgressRemovedSection(int count) {
    return 'Retirées de l\'ajout rapide · $count';
  }

  @override
  String get inProgressRestore => 'Rétablir';

  @override
  String inProgressRestoreLabel(String title) {
    return 'Rétablir $title';
  }

  @override
  String get inProgressRestoredMessage => 'Série rétablie';

  @override
  String get debugMissingEpisodesTitle => 'Debug — épisodes manquants';

  @override
  String get debugMissingEpisodesSubtitle =>
      'Prochains épisodes attendus mais non affichés ci-dessus.';

  @override
  String get debugRecompute => 'Recalculer';

  @override
  String get debugNothingOmitted => 'Rien d\'omis.';

  @override
  String debugGroupCount(String title, int count) {
    return '$title · $count';
  }

  @override
  String debugTitleWithEpisode(String title, String episode) {
    return '$title · $episode';
  }

  @override
  String debugTitleAfterEpisode(String title, String episode) {
    return '$title · après $episode';
  }

  @override
  String get debugQuickAddOptedOut => 'Retirée de l\'ajout rapide';

  @override
  String get debugQuickAddOptedOutDetail => 'Retirée manuellement';

  @override
  String get debugQuickAddNotReleased => 'Prochain épisode pas encore diffusé';

  @override
  String debugQuickAddNotReleasedDetail(String date) {
    return 'Diffusion le $date';
  }

  @override
  String get debugQuickAddNotReleasedUnknown => 'Date de diffusion inconnue';

  @override
  String get debugQuickAddNotPopulated => 'Non ajouté à l\'ajout rapide';

  @override
  String get debugQuickAddNotPopulatedDetail =>
      'Épisode diffusé absent de l\'ajout rapide : essayez Recalculer';

  @override
  String get debugQuickAddNoAirDate => 'Sans date de diffusion';

  @override
  String get debugQuickAddNoAirDateDetail =>
      'L\'épisode n\'a pas de date de diffusion connue';

  @override
  String get debugQuickAddNoCacheData => 'Données de saison absentes du cache';

  @override
  String get debugQuickAddNoCacheDataDetail =>
      'Touchez Recalculer pour récupérer la saison';

  @override
  String upcomingTitle(int count) {
    return 'À venir · $count';
  }

  @override
  String get upcomingGroupReleased => 'Déjà sorties';

  @override
  String get upcomingGroupThisWeek => 'Cette semaine';

  @override
  String get upcomingGroupThisMonth => 'Ce mois-ci';

  @override
  String get upcomingGroupLater => 'Plus tard';

  @override
  String upcomingGroupCount(String label, int count) {
    return '$label · $count';
  }

  @override
  String upcomingUndatedRow(int count) {
    return '$count sans date';
  }

  @override
  String get upcomingUndatedRowSubtitle =>
      'Renouvelées, prévues, épisodes à dater';

  @override
  String upcomingUndatedSection(int count) {
    return 'Sans date · $count';
  }

  @override
  String get upcomingNothingPlanned => 'Rien de prévu.';

  @override
  String upcomingDebugRow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sorties masquées',
      one: '1 sortie masquée',
      zero: '0 sortie masquée',
    );
    return 'Debug · $_temp0';
  }

  @override
  String get upcomingDebugRowSubtitle => 'Voir les raisons';

  @override
  String upcomingMarkSeen(String title) {
    return 'Marquer $title comme vu';
  }

  @override
  String upcomingSeenMessage(String title) {
    return 'Vu · $title';
  }

  @override
  String get upcomingDisableAlert => 'Désactiver l\'alerte';

  @override
  String get upcomingDisableAlertSubtitle =>
      'Le titre n\'apparaîtra plus dans À venir';

  @override
  String upcomingAlertDisabledMessage(String title) {
    return 'Alerte désactivée · $title';
  }

  @override
  String get debugHiddenReleasesTitle => 'Debug — sorties masquées';

  @override
  String get debugHiddenReleasesSubtitle =>
      'Ces éléments existent dans la base mais sont omis ci-dessus.';

  @override
  String get debugReleaseAlreadySeen => 'Déjà vu';

  @override
  String get debugReleaseAlreadySeenDetail => 'Déjà dans l\'historique';

  @override
  String debugReleaseTooOld(int days) {
    return 'Diffusé il y a plus de $days jours';
  }

  @override
  String debugReleaseTooOldDetail(String date) {
    return 'Date de diffusion enregistrée : $date';
  }

  @override
  String get debugReleaseNoDate => 'Aucune date enregistrée';

  @override
  String get listsSortOrderManual => 'Ordre manuel';

  @override
  String get listsSortOrderReleaseDate => 'Date de sortie';

  @override
  String get listsSortOrderShuffle => 'Aléatoire';

  @override
  String listsSortOrderReversed(String order) {
    return '$order inversé';
  }

  @override
  String listsHeaderSubtitle(int count, String order) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments',
      one: '1 élément',
      zero: '0 élément',
    );
    return '$_temp0 · $order';
  }

  @override
  String get listsDisplayGrid2 => 'Grille (2 colonnes)';

  @override
  String get listsDisplayGrid3 => 'Grille (3 colonnes)';

  @override
  String get listsDisplayGrid4 => 'Grille (4 colonnes)';

  @override
  String get listsDisplayDetailedList => 'Liste détaillée';

  @override
  String get listsActionShare => 'Partager la liste';

  @override
  String get listsActionSelect => 'Sélectionner';

  @override
  String get listsSelectAll => 'Tout';

  @override
  String get listsDeselectAll => 'Aucun';

  @override
  String get listsRemove => 'Retirer';

  @override
  String listsRemovedNotification(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments retirés',
      one: '1 élément retiré',
    );
    return '$_temp0';
  }

  @override
  String get listsFillBySwiping => 'Remplir en swipant';

  @override
  String get listsStackSagas => 'Empiler les sagas';

  @override
  String get listsStackSagasHint =>
      'Regrouper les films d\'une même saga en une entrée';

  @override
  String listsSagaMovieCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count films',
      one: '1 film',
    );
    return '$_temp0';
  }

  @override
  String listsSagaSeenProgress(int seen, int total) {
    return '$seen/$total vus';
  }

  @override
  String get listsSagaExpandTooltip => 'Déplier la saga';

  @override
  String get listsSagaCollapseTooltip => 'Replier la saga';

  @override
  String get filtersTitle => 'Filtres';

  @override
  String get filtersSortBy => 'Trier par';

  @override
  String get filtersSortRelevance => 'Pertinence';

  @override
  String get filtersSortRating => 'Mieux notés';

  @override
  String get filtersSortRecent => 'Plus récents';

  @override
  String get filtersSortOldest => 'Plus anciens';

  @override
  String get filtersPeriod => 'Année de sortie';

  @override
  String get filtersPeriodAll => 'Toutes';

  @override
  String get filtersPeriodBefore1990 => 'Avant 1990';

  @override
  String get filtersPeriod1990s => '1990–1999';

  @override
  String get filtersPeriod2000s => '2000–2009';

  @override
  String get filtersPeriod2010s => '2010–2019';

  @override
  String get filtersPeriod2020plus => '2020 et après';

  @override
  String get filtersRatingTitle => 'Note minimale';

  @override
  String get filtersRatingSubtitle => 'Films et séries';

  @override
  String get filtersRatingAll => 'Toutes';

  @override
  String get filtersRating7Plus => '7+';

  @override
  String get filtersRating8Plus => '8+';

  @override
  String get filtersDurationTitle => 'Durée';

  @override
  String get filtersDurationSubtitle => 'Films uniquement';

  @override
  String get filtersDurationNotApplicable => 'Non applicable aux séries';

  @override
  String get filtersDurationAll => 'Toutes';

  @override
  String get filtersDurationUnder105 => 'Moins de 1 h 45';

  @override
  String get filtersDuration105To150 => '1 h 45 à 2 h 30';

  @override
  String get filtersDurationOver150 => 'Plus de 2 h 30';

  @override
  String get filtersHideSeen => 'Masquer ce que j\'ai déjà vu ou lu';

  @override
  String get filtersClearAll => 'Tout effacer';

  @override
  String get filtersShowResults => 'Afficher les résultats';

  @override
  String filtersShowNResults(int count) {
    return 'Afficher $count résultats';
  }

  @override
  String filtersChipSort(String sort) {
    return 'Tri : $sort';
  }

  @override
  String filtersChipRating(String rating) {
    return 'Note $rating+';
  }

  @override
  String get filtersChipHideSeen => 'Non vus';

  @override
  String get historyToday => 'Aujourd\'hui';

  @override
  String get historyYesterday => 'Hier';

  @override
  String historyDayHeaderSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments',
      one: '1 élément',
    );
    return '$_temp0';
  }

  @override
  String get historyModeChronologicalHint => 'Entrées chronologiques';

  @override
  String get historyModeLibraryHint => 'Une entrée par titre';

  @override
  String get historyActionOpenDetail => 'Ouvrir la fiche';

  @override
  String get historyActionDeleteViewing => 'Supprimer ce visionnage';

  @override
  String historyTimesSeen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vu $count fois',
      one: 'Vu 1 fois',
    );
    return '$_temp0';
  }

  @override
  String historyTvLibrarySubtitle(int episodesSeen, int entries) {
    String _temp0 = intl.Intl.pluralLogic(
      episodesSeen,
      locale: localeName,
      other: '$episodesSeen épisodes vus',
      one: '1 épisode vu',
    );
    String _temp1 = intl.Intl.pluralLogic(
      entries,
      locale: localeName,
      other: '$entries entrées',
      one: '1 entrée',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String historyEpisodeSubtitle(int season, int episode) {
    return 'S$season É$episode';
  }

  @override
  String get historySegmentHistory => 'Historique';

  @override
  String get historySegmentLibrary => 'Bibliothèque';

  @override
  String get historySortRecent => 'Date (plus récent)';

  @override
  String get historySortOldest => 'Date (plus ancien)';

  @override
  String get historySortTitleAsc => 'Nom (A–Z)';

  @override
  String get historySortTitleDesc => 'Nom (Z–A)';

  @override
  String get settingsSectionTracking => 'Suivi';

  @override
  String get settingsAdvancedTracking => 'Mode avancé';

  @override
  String get settingsAdvancedTrackingSubtitle =>
      'Saisie de la date et de l\'heure des visionnages, modification d\'entrées passées';

  @override
  String get commonMarkAsSeenWithDots => 'Marquer comme vu…';

  @override
  String get seenRewatchAction => 'Revu';

  @override
  String get seenRewatchActionWithDots => 'Revu…';

  @override
  String seenSummaryOnce(String date) {
    return 'Vu 1 fois · le $date';
  }

  @override
  String seenSummaryMultiple(int count, String date) {
    return 'Vu $count fois · dernière fois le $date';
  }

  @override
  String seenAddedMessage(String title) {
    return 'Marqué comme vu · $title';
  }

  @override
  String get seenFutureDateError =>
      'La date de visionnage ne peut pas être dans le futur';

  @override
  String seenOrdinal(String ordinal) {
    String _temp0 = intl.Intl.selectLogic(ordinal, {
      '1': '1er',
      'other': '${ordinal}e',
    });
    return '$_temp0 visionnage';
  }

  @override
  String get seenEditViewing => 'Modifier la date';

  @override
  String get seenVisionnagesSectionTitle => 'Visionnages';

  @override
  String get settingsPreviousEpisodes => 'Épisodes précédents non vus';

  @override
  String get settingsPreviousEpisodesSubtitle =>
      'Action à proposer quand des épisodes antérieurs ne sont pas vus';

  @override
  String get settingsPreviousEpisodesAsk => 'Demander';

  @override
  String get settingsPreviousEpisodesAll => 'Tous vus';

  @override
  String get settingsPreviousEpisodesOne => 'Laisser';

  @override
  String seenPreviousUnseenPrompt(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count épisodes précédents ne sont pas vus. Les marquer comme vus aussi ?',
      one: '1 épisode précédent n\'est pas vu. Le marquer comme vu aussi ?',
    );
    return '$_temp0';
  }

  @override
  String get seenPreviousMarkAll => 'Oui, tout marquer vu';

  @override
  String get seenPreviousOnlyThis => 'Non, seulement cet épisode';

  @override
  String get seenRememberChoice => 'Se souvenir de mon choix';

  @override
  String seenBatchAddedMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return 'Marqués comme vus · $_temp0';
  }

  @override
  String get detailWhereToWatch => 'Où regarder';

  @override
  String get detailWatchFlatrate => 'Abonnement';

  @override
  String get detailWatchRent => 'Location';

  @override
  String get detailWatchBuy => 'Achat';

  @override
  String get detailWatchFree => 'Gratuit';

  @override
  String get detailWatchJustWatchAttribution =>
      'Données fournies par JustWatch';

  @override
  String get settingsWatchProvidersCountry => 'Pays des plateformes';

  @override
  String get settingsWatchProvidersCountrySubtitle =>
      'Région pour les offres de streaming';

  @override
  String settingsWatchProvidersCountrySystem(String country) {
    return 'Système ($country)';
  }

  @override
  String get settingsAboutJustWatch =>
      'Données de streaming fournies par JustWatch.';

  @override
  String get personDirecting => 'Réalisation / Création';

  @override
  String get personActing => 'Interprète';

  @override
  String personSeenCount(int seen, int total) {
    return '$seen sur $total vus';
  }

  @override
  String get personOfflineNoData =>
      'Aucune information en cache pour cette personne.';

  @override
  String sagaHeader(String name) {
    return 'Saga · $name';
  }

  @override
  String get sagaHeaderDefault => 'Saga';

  @override
  String sagaSeenCount(int seen, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      seen,
      locale: localeName,
      other: '$seen films vus sur $total',
      one: '1 film vu sur $total',
      zero: '0 film vu sur $total',
    );
    return '$_temp0';
  }

  @override
  String get sagaCurrentItem => 'Cette fiche';

  @override
  String get sagaUpcoming => 'À venir';

  @override
  String sagaUpcomingWithYear(String year) {
    return 'À venir ($year)';
  }

  @override
  String sagaAddMissing(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ajouter $count films manquants à « $list »',
      one: 'Ajouter 1 film manquant à « $list »',
    );
    return '$_temp0';
  }

  @override
  String sagaMissingAdded(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count films ajoutés à « $list »',
      one: '1 film ajouté à « $list »',
    );
    return '$_temp0';
  }

  @override
  String get sagaBooksRow => 'Livres';

  @override
  String get sagaFilmsRow => 'Films';

  @override
  String sagaReadCount(int read, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      read,
      locale: localeName,
      other: '$read livres lus sur $total',
      one: '1 livre lu sur $total',
      zero: '0 livre lu sur $total',
    );
    return '$_temp0';
  }

  @override
  String sagaMixedCount(int seen, int filmsTotal, int read, int booksTotal) {
    String _temp0 = intl.Intl.pluralLogic(
      seen,
      locale: localeName,
      other: '$seen films vus sur $filmsTotal',
      one: '1 film vu sur $filmsTotal',
      zero: '0 film vu sur $filmsTotal',
    );
    String _temp1 = intl.Intl.pluralLogic(
      read,
      locale: localeName,
      other: '$read livres lus sur $booksTotal',
      one: '1 livre lu sur $booksTotal',
      zero: '0 livre lu sur $booksTotal',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String detailSeasonEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return '$_temp0';
  }

  @override
  String detailSeasonSeenShort(int seen, int total) {
    return '$seen/$total vus';
  }

  @override
  String get togetherSessionSetup => 'Préparer la séance';

  @override
  String get togetherWeAreChoosing => 'Nous choisissons';

  @override
  String get togetherChoiceAny => 'Film ou série';

  @override
  String get togetherChoiceMovie => 'Un film';

  @override
  String get togetherChoiceTv => 'Une série';

  @override
  String get togetherMyListLabel => 'Ma liste :';

  @override
  String get togetherWarningNotice =>
      'Le QR contient votre liste : ceux qui le scannent la voient.';

  @override
  String get togetherScanQrButton => 'Scanner le QR d\'un ami';

  @override
  String get togetherParticipantsTitle => 'Participants';

  @override
  String get togetherYouHost => 'Moi (Hôte)';

  @override
  String get togetherHostInitials => 'MOI';

  @override
  String get togetherFriendName => 'Ami';

  @override
  String togetherItemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres',
      one: '1 titre',
      zero: '0 titre',
    );
    return '$_temp0';
  }

  @override
  String manualMediaNotShared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count médias ajoutés à la main ne sont pas partagés',
      one: '1 média ajouté à la main n\'est pas partagé',
    );
    return '$_temp0';
  }

  @override
  String get togetherScanPrompt => 'Scannez au moins un ami pour continuer';

  @override
  String get togetherSeeCommonTitles => 'Voir les titres en commun';

  @override
  String togetherCommonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count en commun',
      one: '1 titre en commun',
      zero: 'Aucun titre en commun',
    );
    return '$_temp0';
  }

  @override
  String togetherAlmostSection(int k, int n) {
    return 'Presque : dans $k listes sur $n';
  }

  @override
  String togetherVoteLimitNotice(int count) {
    return 'Le vote porte sur les 6 titres les mieux notés (sur $count)';
  }

  @override
  String get togetherEmptyCommonTitle => 'Aucun titre en commun';

  @override
  String get togetherEmptyCommonMessage =>
      'Aucun de vos titres ne correspond sur toutes les listes. Regardez la section « Presque » ci-dessous !';

  @override
  String get togetherRandomPick => 'Tirage au sort';

  @override
  String get togetherSwipeVote => 'Voter en swipant';

  @override
  String get togetherWatchThis => 'On le regarde !';

  @override
  String get togetherResetSession => 'Réinitialiser la séance';

  @override
  String get togetherResetConfirm =>
      'Réinitialiser cette séance et effacer tous les participants scannés ?';

  @override
  String get togetherHideSeen => 'Masquer les vus';

  @override
  String togetherMultiQrPart(int current, int total) {
    return 'Partie $current sur $total';
  }

  @override
  String togetherScanNextPart(int current, int total) {
    return 'Scannez la partie suivante ($current/$total)';
  }

  @override
  String get togetherLeaveVoteTitle => 'Quitter le vote';

  @override
  String get togetherLeaveVoteConfirm =>
      'Les votes déjà donnés seront perdus. Les participants restent dans la séance.';

  @override
  String get togetherLeaveVoteButton => 'Quitter';

  @override
  String get togetherYourTurn => 'À vous de voter';

  @override
  String get togetherHostStartVote => 'Je vote';

  @override
  String togetherPassPhone(String name) {
    return 'Passez le téléphone à $name';
  }

  @override
  String get togetherParticipantStartVote => 'C\'est parti !';

  @override
  String togetherVoteProgress(int current, int total) {
    return 'Titre $current sur $total';
  }

  @override
  String get togetherVoteYes => 'Oui';

  @override
  String get togetherVoteNo => 'Non';

  @override
  String get togetherTonightChoice => 'Le choix du soir';

  @override
  String get togetherUnanimousVote => 'Unanimité !';

  @override
  String togetherVoteCountFraction(int count, int total) {
    return '$count votes sur $total';
  }

  @override
  String get togetherTieBadge => 'Égalité';

  @override
  String get togetherOtherTitles => 'Autres titres';

  @override
  String get togetherReviewList => 'Revoir la liste';

  @override
  String togetherWatchingToast(String title) {
    return 'Bon visionnage de $title !';
  }

  @override
  String get togetherChoiceBook => 'Un livre';

  @override
  String get togetherVotePromptBook => 'Envie de le lire ?';

  @override
  String get togetherStartBook => 'On le commence';

  @override
  String swiperDiscardedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres écartés',
      one: '1 titre écarté',
      zero: 'Aucun titre écarté',
    );
    return '$_temp0';
  }

  @override
  String get swiperResetButton => 'Réinitialiser';

  @override
  String get swiperResetConfirmTitle => 'Réinitialiser les choix de swipe ?';

  @override
  String get swiperResetConfirmMessage =>
      'Les titres que vous aviez écartés pourront réapparaître dans le mode swipe. Les succès déjà obtenus sont conservés.';

  @override
  String get swiperResetSuccessToast => 'Choix de swipe réinitialisés';

  @override
  String get settingsAboutTmdb =>
      'Ce produit utilise l\'API TMDB mais n\'est ni approuvé ni certifié par TMDB.';

  @override
  String get listsMoveOrCopy => 'Déplacer ou copier vers une autre liste';

  @override
  String get listsMoveOrCopyTitle => 'Déplacer ou copier vers…';

  @override
  String get listsActionMove => 'Déplacer';

  @override
  String get listsActionCopy => 'Copier';

  @override
  String listsMovedNotification(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments déplacés vers $list',
      one: '1 élément déplacé vers $list',
    );
    return '$_temp0';
  }

  @override
  String listsCopiedNotification(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments copiés vers $list',
      one: '1 élément copié vers $list',
    );
    return '$_temp0';
  }

  @override
  String get manualMediaAddTitle => 'Ajouter à la main';

  @override
  String get manualMediaEditTitle => 'Modifier le média';

  @override
  String get manualMediaNotFoundAdd => 'Introuvable ? Ajoutez-le';

  @override
  String get manualMediaBadge => 'Ajouté à la main';

  @override
  String get manualMediaOpenLink => 'Ouvrir le lien';

  @override
  String get manualMediaEditAction => 'Modifier';

  @override
  String get manualMediaDeleteAction => 'Supprimer';

  @override
  String get manualMediaDeleteTitle => 'Supprimer ce média ?';

  @override
  String manualMediaDeleteMessage(String title) {
    return 'Supprimer « $title » ainsi que tout son historique, ses listes et ses favoris ? Cette action est irréversible.';
  }

  @override
  String get manualMediaKindLabel => 'Type';

  @override
  String get manualMediaKindMovie => 'Film';

  @override
  String get manualMediaKindTv => 'Série';

  @override
  String get manualMediaKindVideo => 'Vidéo';

  @override
  String get manualMediaKindVideoSeries => 'Série de vidéos';

  @override
  String get manualMediaFillTitle => 'Remplir depuis un lien';

  @override
  String get manualMediaFillHint =>
      'Remplissez les champs depuis un lien YouTube, Vimeo, Dailymotion ou tout autre lien.';

  @override
  String get manualMediaFillUrlLabel => 'Lien de la vidéo (URL)';

  @override
  String get manualMediaFillButton => 'Remplir';

  @override
  String get manualMediaFillDone => 'Champs remplis depuis le lien';

  @override
  String get manualMediaFillErrorInvalid => 'Ce lien n\'est pas valide.';

  @override
  String get manualMediaFillErrorNotFound => 'Aucune vidéo trouvée à ce lien.';

  @override
  String get manualMediaFillErrorNetwork =>
      'Impossible de charger ce lien. Vérifiez votre connexion et réessayez.';

  @override
  String get manualMediaFillErrorNoMetadata =>
      'Aucune information trouvée à ce lien.';

  @override
  String get manualMediaDuplicateTitle => 'Déjà ajouté';

  @override
  String manualMediaDuplicateMessage(String title) {
    return '« $title » est déjà ajouté depuis ce lien. Ouvrir ou remplir les champs quand même ?';
  }

  @override
  String get manualMediaDuplicateOpen => 'Ouvrir';

  @override
  String get manualMediaDuplicateFill => 'Remplir quand même';

  @override
  String get manualMediaTitleLabel => 'Titre *';

  @override
  String get manualMediaTitleRequired => 'Le titre est obligatoire';

  @override
  String get manualMediaOriginalTitleLabel => 'Titre original';

  @override
  String get manualMediaOverviewLabel => 'Synopsis';

  @override
  String get manualMediaReleaseDateLabel =>
      'Date de sortie (AAAA ou AAAA-MM-JJ)';

  @override
  String get manualMediaRuntimeLabel => 'Durée (minutes)';

  @override
  String get manualMediaEpisodeRuntimeLabel => 'Durée par épisode (minutes)';

  @override
  String get manualMediaInvalidNumber => 'Saisissez un nombre positif';

  @override
  String get manualMediaSeasonsSection => 'Saisons et épisodes';

  @override
  String manualMediaSeasonLabel(int number) {
    return 'Saison $number';
  }

  @override
  String get manualMediaEpisodesLabel => 'Épisodes';

  @override
  String get manualMediaAddSeason => 'Ajouter une saison';

  @override
  String get manualMediaRemoveSeason => 'Supprimer la saison';

  @override
  String get manualMediaPosterSection => 'Image';

  @override
  String get manualMediaPickImage => 'Choisir dans la galerie';

  @override
  String get manualMediaPosterUrlLabel => 'URL de l\'image';

  @override
  String get manualMediaClearImage => 'Retirer l\'image';

  @override
  String get manualMediaGenresLabel => 'Genres (séparés par des virgules)';

  @override
  String get manualMediaCountriesLabel =>
      'Pays d\'origine (séparés par des virgules, ex. FR, US)';

  @override
  String get manualMediaSourceUrlLabel => 'Lien d\'origine (URL)';

  @override
  String get manualMediaSave => 'Enregistrer';

  @override
  String get manualMediaSaveError =>
      'Impossible d\'enregistrer ce média. Réessayez.';

  @override
  String get manualMediaEpisodeLinksTitle =>
      'Ajouter les épisodes depuis des liens';

  @override
  String get manualMediaEpisodeLinksHint =>
      'Collez un lien de vidéo par ligne — chaque lien devient un épisode de la saison 1. YouTube, Vimeo, Dailymotion et la plupart des pages web fonctionnent.';

  @override
  String get manualMediaEpisodeLinksLabel => 'Liens des vidéos (un par ligne)';

  @override
  String get manualMediaEpisodeLinksAdd => 'Ajouter les épisodes';

  @override
  String manualMediaEpisodeLinksProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String manualMediaEpisodeLinksTooMany(int count) {
    return 'Seuls les $count premiers liens sont traités.';
  }

  @override
  String manualMediaEpisodeLinksAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes ajoutés',
      one: '1 épisode ajouté',
      zero: 'Aucun épisode ajouté',
    );
    return '$_temp0';
  }

  @override
  String manualMediaEpisodeLinksAddedPartial(int count, int missing) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes ajoutés',
      one: '1 épisode ajouté',
      zero: 'Aucun épisode ajouté',
    );
    String _temp1 = intl.Intl.pluralLogic(
      missing,
      locale: localeName,
      other: '$missing sans information',
      one: '1 sans information',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get manualMediaEpisodeLinksError =>
      'Impossible d\'ajouter les épisodes. Réessayez.';

  @override
  String get manualMediaEpisodeRemove => 'Supprimer l\'épisode';

  @override
  String get manualMediaEpisodeRemoveAll => 'Tout supprimer';

  @override
  String manualMediaOneSeasonLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '1 saison · $count épisodes',
      one: '1 saison · 1 épisode',
    );
    return '$_temp0';
  }

  @override
  String get bookStatusToRead => 'À lire';

  @override
  String get bookStatusReading => 'En cours';

  @override
  String get bookStatusRead => 'Lu';

  @override
  String bookPageOf(int page, int total) {
    return 'p. $page sur $total';
  }

  @override
  String bookPageOnly(int page) {
    return 'p. $page';
  }

  @override
  String bookPercent(int percent) {
    return '$percent %';
  }

  @override
  String bookPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String get bookPageCountUnknown => 'Nombre de pages inconnu';

  @override
  String get bookCurrentPageLabel => 'Page actuelle';

  @override
  String bookPagesBack(int count) {
    return 'Reculer de $count pages';
  }

  @override
  String bookPagesForward(int count) {
    return 'Avancer de $count pages';
  }

  @override
  String bookReadOnce(String date) {
    return 'Lu · terminé le $date';
  }

  @override
  String bookReadTimes(int count, String date) {
    return 'Lu $count fois · terminé le $date';
  }

  @override
  String get bookReadAgain => 'Relu';

  @override
  String get bookReadAdded => 'Lecture ajoutée';

  @override
  String get bookFinished => 'Livre terminé';

  @override
  String bookPageUpdated(int page) {
    return 'Page $page';
  }

  @override
  String bookStatusChanged(String status) {
    return 'Passé en « $status »';
  }

  @override
  String get bookAddToRead => 'À lire';

  @override
  String get bookAddOptions => 'Autres choix d\'ajout';

  @override
  String bookAdded(String status) {
    return 'Ajouté à « $status »';
  }

  @override
  String get bookMoreActions => 'Plus d\'actions';

  @override
  String get bookEditPageCount => 'Modifier le nombre de pages';

  @override
  String get bookPageCountUpdated => 'Nombre de pages modifié';

  @override
  String get bookPageCountInvalid =>
      'Saisissez un nombre de pages supérieur à 0';

  @override
  String get bookEditSeries => 'Modifier le cycle';

  @override
  String get bookSeriesName => 'Nom du cycle';

  @override
  String get bookSeriesPosition => 'Tome (facultatif)';

  @override
  String get bookSeriesRemove => 'Retirer du cycle';

  @override
  String get bookSeriesNameRequired => 'Saisissez un nom de cycle';

  @override
  String get bookSeriesInvalid => 'Saisissez un tome supérieur à 0';

  @override
  String get bookSeriesUpdated => 'Cycle mis à jour';

  @override
  String bookSeriesChip(String name, String volume) {
    return '$name · tome $volume';
  }

  @override
  String get bookDeleteLastRead => 'Supprimer la dernière lecture';

  @override
  String bookDeleteReadMessage(String date) {
    return 'La lecture terminée le $date sera supprimée.';
  }

  @override
  String get bookReadDeleted => 'Lecture supprimée';

  @override
  String get bookRemove => 'Retirer de mes livres';

  @override
  String bookRemoveMessage(String title) {
    return '« $title », sa progression et ses lectures seront supprimées.';
  }

  @override
  String bookRemoved(String title) {
    return '« $title » retiré';
  }

  @override
  String get bookFinishedOn => 'Terminé le';

  @override
  String get bookReadsSectionTitle => 'Lectures';

  @override
  String bookReadOrdinal(String ordinal) {
    String _temp0 = intl.Intl.selectLogic(ordinal, {
      '1': '1re',
      'other': '${ordinal}e',
    });
    return '$_temp0 lecture';
  }

  @override
  String get bookDeleteRead => 'Supprimer cette lecture';

  @override
  String get bookReadDateUpdated => 'Date modifiée';

  @override
  String bookPagesShort(int count) {
    return '$count p.';
  }

  @override
  String get discoverBooksHint => 'Cherchez un titre, un auteur ou un ISBN.';

  @override
  String get discoverBooksUnavailable => 'Livres indisponibles pour le moment.';

  @override
  String get discoverBooksFiltersExcluded =>
      'Les filtres de note, de durée et de genre ne s\'appliquent pas aux livres.';

  @override
  String get manualBookAddTitle => 'Ajouter un livre';

  @override
  String get manualBookAuthorsLabel => 'Auteurs (séparés par des virgules)';

  @override
  String get manualBookPagesLabel => 'Nombre de pages';

  @override
  String get manualBookIsbnLabel => 'ISBN';

  @override
  String get manualBookIsbnInvalid => 'ISBN invalide';

  @override
  String get manualBookIsbnEmpty => 'Saisissez un ISBN à rechercher';

  @override
  String get manualBookIsbnLookupTooltip => 'Rechercher le livre par ISBN';

  @override
  String get manualBookIsbnScanTooltip => 'Scanner le code-barres';

  @override
  String get manualBookScanTitle => 'Scanner le code-barres';

  @override
  String get manualBookScanHint => 'Visez le code-barres au dos du livre';

  @override
  String get manualBookIsbnNotFound =>
      'Aucun livre trouvé pour cet ISBN, remplissez le formulaire à la main';

  @override
  String get manualBookLookupError =>
      'Impossible de rechercher cet ISBN. Vérifiez votre connexion et réessayez.';

  @override
  String get manualBookAddToLibrary => 'Ajouter ce livre';

  @override
  String get manualBookFillForm => 'Remplir le formulaire';

  @override
  String get manualBookFoundInCatalogue =>
      'Ce livre est dans le catalogue : ajoutez-le directement ou utilisez-le pour remplir le formulaire.';

  @override
  String get manualBookAlreadyInLibrary => 'Déjà dans votre bibliothèque';

  @override
  String get manualBookLinkLabel => 'Lien (Babelio, éditeur, Wikipédia…)';

  @override
  String get manualBookLinkFillTooltip =>
      'Remplir le formulaire à partir de ce lien';

  @override
  String get manualBookLinkEmpty => 'Collez un lien';

  @override
  String get manualBookLinkInvalid => 'Ce lien n\'est pas valide';

  @override
  String get manualBookLinkNotFound => 'Aucun livre trouvé à ce lien';

  @override
  String get manualBookLinkNoMetadata =>
      'Aucune information de livre sur cette page, remplissez le formulaire à la main';

  @override
  String get manualBookLinkNetworkError =>
      'Impossible de récupérer ce lien. Vérifiez votre connexion et réessayez.';

  @override
  String get manualBookLinkFilled => 'Formulaire rempli à partir du lien';

  @override
  String get googleBooksKeyExplanation =>
      'Lorsqu\'un livre n\'est pas trouvé par ISBN sur Open Library, MediaVore peut le rechercher sur Google Books avec une clé d\'API gratuite. Votre clé est stockée de façon sécurisée sur cet appareil.';

  @override
  String get googleBooksKeyHint => 'Collez votre clé d\'API Google Books';

  @override
  String get googleBooksKeySaved => 'Clé Google Books enregistrée.';

  @override
  String get googleBooksKeyRemove => 'Supprimer la clé';

  @override
  String get googleBooksKeyPromptTitle =>
      'Ajouter une clé d\'API Google Books ?';

  @override
  String get googleBooksKeyPromptMessage =>
      'Aucun livre trouvé pour cet ISBN. Une clé d\'API Google Books gratuite permet à MediaVore de rechercher les livres qu\'Open Library ne connaît pas.';

  @override
  String get googleBooksKeyPromptDismiss => 'Ne plus me demander';

  @override
  String get googleBooksKeyPromptNotNow => 'Plus tard';

  @override
  String get googleBooksKeyPromptAddKey => 'Ajouter une clé';

  @override
  String get googleBooksQuotaExceeded =>
      'Le quota de recherche Google Books est épuisé. Réessayez dans quelques minutes.';

  @override
  String get googleBooksInvalidApiKey =>
      'Votre clé d\'API Google Books a été refusée. Vérifiez-la dans vos paramètres et réessayez.';

  @override
  String get googleBooksServiceDisabled =>
      'Books API n\'est pas activée dans votre projet Google Cloud. Activez-la (étape 2 dans Moi › Identifiant d\'API Google Books) puis réessayez.';

  @override
  String get googleBooksKeyServiceBlocked =>
      'Votre clé d\'API est limitée à d\'autres API. Ajoutez Books API aux restrictions de la clé (étape 4 dans Moi › Identifiant d\'API Google Books).';

  @override
  String get googleBooksKeyStepsTitle => 'Obtenir une clé';

  @override
  String get googleBooksKeyStep1 =>
      'Ouvrez la console Google Cloud et créez un projet (ou choisissez-en un existant).';

  @override
  String get googleBooksKeyStep2 =>
      'Dans API et services › Bibliothèque, recherchez « Books API » et cliquez sur Activer. À faire en premier : sinon Books API n\'apparaît pas dans les restrictions de la clé et les recherches échouent.';

  @override
  String get googleBooksKeyStep3 =>
      'Dans API et services › Identifiants, cliquez sur Créer des identifiants › Clé API.';

  @override
  String get googleBooksKeyStep4 =>
      'Modifiez la clé : dans Restrictions relatives aux API, choisissez Restreindre la clé, cochez Books API puis Enregistrer.';

  @override
  String get googleBooksKeyStep5 => 'Copiez la clé et collez-la ci-dessous.';

  @override
  String get googleBooksKeyFirstLabel => 'À faire d\'abord';

  @override
  String get googleBooksKeyEnableApi => 'Activer Books API';

  @override
  String get googleBooksKeyOpenCredentials => 'Ouvrir les identifiants';

  @override
  String get googleBooksKeyFreeNote =>
      'La clé est gratuite : Google accorde un quota quotidien et Books API ne demande aucun compte de facturation. Elle reste enregistrée sur cet appareil.';

  @override
  String homeUpdateBookPage(String title) {
    return 'Mettre à jour la page de « $title »';
  }

  @override
  String get bookListRead => 'Lus';

  @override
  String get bookListSortAuthor => 'Auteur';

  @override
  String libraryBookListRowLabel(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count livres',
      one: '1 livre',
      zero: 'aucun livre',
    );
    return '$name, $_temp0';
  }

  @override
  String get libraryBookListsHelp =>
      'Les livres sont rangés automatiquement selon leur statut. Changez le statut depuis la fiche du livre. Les listes personnalisées ne contiennent que des films et des séries.';

  @override
  String get historyBookFinished => 'Livre terminé';

  @override
  String historyTimesRead(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lu $count fois',
      one: 'Lu 1 fois',
    );
    return '$_temp0';
  }

  @override
  String historyLastFinishedOn(String date) {
    return 'dernière fin le $date';
  }

  @override
  String get readingBooksRead => 'Livres lus';

  @override
  String readingPages(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pages',
      one: '1 page',
      zero: '0 page',
    );
    return '$_temp0';
  }

  @override
  String get statsReading => 'Lecture';

  @override
  String get statsReadingReads => 'Livres lus, relectures comprises';

  @override
  String get statsReadingFinished => 'Titres terminés';

  @override
  String statsReadingFinishedValue(int read, int total) {
    return '$read sur $total';
  }

  @override
  String get statsReadingPages => 'Pages lues';

  @override
  String get statsReadingAverage => 'Moyenne par livre lu';

  @override
  String get settingsCheckForUpdates => 'Rechercher une mise à jour';

  @override
  String settingsCurrentVersion(String version) {
    return 'Version actuelle : v$version';
  }

  @override
  String get settingsAutoCheckUpdates =>
      'Vérifier les mises à jour au démarrage';

  @override
  String get settingsAutoCheckUpdatesSubtitle =>
      'Notifier lorsqu\'une nouvelle version GitHub est disponible';

  @override
  String get updateChecking => 'Recherche de mise à jour…';

  @override
  String updateUpToDate(String version) {
    return 'Vous utilisez déjà la dernière version (v$version)';
  }

  @override
  String updateAvailableTitle(String tag) {
    return 'Mise à jour disponible : $tag';
  }

  @override
  String updateAvailableBanner(String tag) {
    return 'MediaVore $tag est disponible';
  }

  @override
  String get updateViewAction => 'Voir';

  @override
  String get updateNoChangelog => 'Aucune note de version fournie.';

  @override
  String get updateDownloadAndInstall => 'Télécharger et installer';

  @override
  String get updateInstallButton => 'Installer';

  @override
  String get updateOpenReleasePage => 'Ouvrir la page de la release';

  @override
  String get updateLater => 'Plus tard';

  @override
  String updateDownloading(int percent) {
    return 'Téléchargement… $percent %';
  }

  @override
  String get updateVerifyingSha256 => 'Vérification de l\'empreinte SHA-256…';

  @override
  String get updateIosNotice =>
      'L\'installation directe n\'est pas disponible sur cette plateforme. Ouvrez la page de la release dans votre navigateur pour mettre à jour.';

  @override
  String get updateErrorNetwork =>
      'Erreur réseau lors de la vérification des mises à jour.';

  @override
  String get updateErrorRateLimit =>
      'Limite d\'appels à l\'API GitHub atteinte. Réessayez plus tard.';

  @override
  String get updateErrorServer => 'Impossible de joindre GitHub Releases.';

  @override
  String get updateErrorParsing => 'Réponse inattendue de GitHub.';

  @override
  String get updateErrorChecksum =>
      'La vérification SHA-256 a échoué. Le fichier téléchargé a été supprimé par sécurité.';

  @override
  String get updateErrorNoChecksum =>
      'Cette release n\'a pas d\'empreinte SHA-256 : la mise à jour n\'a pas été téléchargée. Vous pouvez ouvrir la page de la release dans votre navigateur.';

  @override
  String get updateErrorNoApk => 'Aucun fichier APK trouvé dans cette release.';

  @override
  String get updateErrorInstallFailed =>
      'Impossible de lancer l\'installeur système (par exemple si la signature de l\'application diffère). Vous pouvez ouvrir la page de la release dans votre navigateur.';

  @override
  String get updateErrorUnknown => 'Une erreur inattendue est survenue.';

  @override
  String get onboardingSkip => 'Passer';

  @override
  String get onboardingStart => 'Commencer';

  @override
  String get onboardingNext => 'Suivant';

  @override
  String get onboardingDone => 'Terminer';

  @override
  String get onboardingWelcomeTitle => 'Bienvenue dans MediaVore';

  @override
  String get onboardingWelcomeBody =>
      'Suivez les films et séries que vous regardez, organisez vos listes et recevez des alertes de sortie, sans compte. Toutes vos données restent sur votre appareil.';

  @override
  String get onboardingTourDiscoverTitle => 'Accueil & Découvrir';

  @override
  String get onboardingTourDiscoverBody =>
      'Retrouvez quoi regarder ce soir et les prochaines sorties dans Accueil, ou recherchez et explorez les tendances dans Découvrir.';

  @override
  String get onboardingTourLibraryTitle => 'Bibliothèque & Ensemble';

  @override
  String get onboardingTourLibraryBody =>
      'Organisez votre liste à voir, vos listes personnalisées et votre historique dans Bibliothèque, ou votez à plusieurs pour choisir le titre du soir.';

  @override
  String get onboardingTourMeTitle => 'Moi & vos données';

  @override
  String get onboardingTourMeBody =>
      'Consultez vos statistiques et succès, sauvegardez vos données et gérez votre clé d\'API TMDB à tout moment dans Moi › Paramètres.';

  @override
  String get onboardingImportTitle => 'Vous avez une sauvegarde MediaVore ?';

  @override
  String get onboardingImportBody =>
      'Si vous avez exporté vos listes, votre historique ou vos alertes depuis un autre appareil, vous pouvez les restaurer maintenant.';

  @override
  String get onboardingImportButton => 'Importer une sauvegarde';

  @override
  String get onboardingImportSkip => 'Non merci';

  @override
  String get settingsReviewOnboarding => 'Revoir l\'introduction';

  @override
  String get settingsReviewOnboardingSubtitle =>
      'Revoir l\'écran de bienvenue et la visite guidée';

  @override
  String get filtersExcludeGenres => 'Exclure des genres';

  @override
  String get filtersLanguageTitle => 'Langue originale';

  @override
  String get filtersLanguageAll => 'Toutes les langues';

  @override
  String get filtersHideUnreleased => 'Masquer les films non sortis';

  @override
  String filtersChipExcludeGenre(String genre) {
    return 'Sans $genre';
  }

  @override
  String get filtersChipHideUnreleased => 'Déjà sortis';

  @override
  String get swiperFilteredEmptyTitle =>
      'Aucun film ne correspond à ces filtres';

  @override
  String get swiperFilteredEmptyMessage =>
      'Essayez d\'élargir vos filtres pour découvrir plus de films.';

  @override
  String get swiperWidenFilters => 'Élargir les filtres';

  @override
  String get bookAdaptationsTitle => 'Adaptations';

  @override
  String get bookAdaptationAdd => 'Ajouter';

  @override
  String get bookAdaptationEmpty => 'Aucun film ou série lié pour l\'instant.';

  @override
  String get bookAdaptationRemove => 'Délier';

  @override
  String get bookAdaptationSeen => 'Vu';

  @override
  String get bookAdaptationUntitled => 'Sans titre';

  @override
  String get bookAdaptationSearchTitle => 'Lier un film ou une série';

  @override
  String get bookAdaptationSearchHint => 'Rechercher sur TMDB';

  @override
  String get bookAdaptationSearchEmpty => 'Aucun résultat.';

  @override
  String get bookAdaptationAddFailed => 'Impossible de lier ce titre.';

  @override
  String get mediaAdaptedFromTitle => 'Adapté de';

  @override
  String get mediaAdaptedFromInLibrary => 'Dans votre bibliothèque';

  @override
  String get authorBiography => 'Biographie';

  @override
  String get authorBibliography => 'Bibliographie';

  @override
  String get authorAdaptations => 'Adaptations';

  @override
  String authorProgressCount(int count, int total) {
    return '$count sur $total vus ou lus';
  }

  @override
  String get authorNoWorks => 'Aucune œuvre trouvée pour cet auteur.';

  @override
  String get authorLoadFailed => 'Impossible de charger cet auteur.';
}
