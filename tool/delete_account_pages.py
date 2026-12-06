# Writes landing/delete-account/<lang>/index.html (en at the root) for people-release A7.
# Run from the repo root: python3 -I tool/delete_account_pages.py "$PWD"
import json, os, sys
root = sys.argv[1]
LANGS = ['en','cs','de','es','fr','he','it','nb','nl','pl','pt','ru','sv']
NAMES = {'en':'English','cs':'Čeština','de':'Deutsch','es':'Español','fr':'Français','he':'עברית','it':'Italiano',
         'nb':'Norsk','nl':'Nederlands','pl':'Polski','pt':'Português','ru':'Русский','sv':'Svenska'}
T = {
 'en': dict(title="Delete your gate account", desc="How to delete your ZigDash gate access account, and what is kept afterwards.",
   lead="For the account you sign in with to open gates in ZigDash ({ga}).", app="In the app",
   s1="Open ZigDash.", s2="Go to <strong>{st} › {ga}</strong>.", s3="Tap <strong>{da}</strong> and confirm.",
   owner="If you own a home, People turns off there and everyone you invited loses access.",
   email="By email", emailt="Write to {mail} from the email address you sign in with. We delete the account within 30 days.",
   dl="What is deleted", dlt="Your email address, your name, your phones, your sign-ins, your notices and your place in every home.",
   kept="What is kept, and for how long", k1="Your gate presses, without your name, for 12 months.",
   k2="The gate history on the home owner's hub keeps your name until newer events push it out (it keeps the last 300).",
   k3="For 30 days, a scrambled copy of your address, so that signing in again within 30 days needs the home owner's approval again.",
   k4="Encrypted backups of the server, for up to 30 days.", k5="Records of ownership moves and support requests about you, with your address removed, for 24 months.", k6="The email service's log of emails sent to you (Resend), for up to 30 days.", more="More in the {pp}.", pp="privacy policy", ppf="Privacy policy"),
 'he': dict(title="מחיקת חשבון השערים", desc="איך מוחקים את חשבון הגישה לשערים ב-ZigDash, ומה נשמר אחרי זה.",
   lead="לחשבון שאיתו נכנסים כדי לפתוח שערים ב-ZigDash ({ga}).", app="באפליקציה",
   s1="פותחים את ZigDash.", s2="נכנסים ל<strong>{st} › {ga}</strong>.", s3="מקישים על <strong>{da}</strong> ומאשרים.",
   owner="אם יש לך בית משלך, People נכבה בו וכל מי שהזמנת מאבד את הגישה.",
   email="במייל", emailt="כותבים ל-{mail} מכתובת המייל שאיתה נכנסים. נמחק את החשבון בתוך 30 יום.",
   dl="מה נמחק", dlt="כתובת המייל, השם, הטלפונים, הכניסות, ההתראות והמקום שלך בכל בית.",
   kept="מה נשמר, ולכמה זמן", k1="הפתיחות שלך, בלי שמך, למשך 12 חודשים.",
   k2="יומן השער בבקר של בעל הבית שומר את שמך עד שאירועים חדשים דוחקים אותו (נשמרים 300 האחרונים).",
   k3="למשך 30 יום, עותק מעורבל של הכתובת שלך, כך שכניסה מחדש בתוך 30 יום צריכה שוב את אישור בעל הבית.",
   k4="גיבויים מוצפנים של השרת, עד 30 יום.", k5="רישומים של העברות בעלות ובקשות תמיכה שנוגעים לך, בלי הכתובת שלך, למשך 24 חודשים.", k6="יומן המיילים שנשלחו אליך אצל שירות המייל (Resend), עד 30 יום.", more="עוד ב{pp}.", pp="מדיניות הפרטיות", ppf="מדיניות פרטיות"),
 'cs': dict(title="Smazání účtu pro brány", desc="Jak smazat účet pro přístup k bránám v ZigDash a co se uchová potom.",
   lead="Pro účet, kterým se přihlašujete k otevírání bran v ZigDash ({ga}).", app="V aplikaci",
   s1="Otevřete ZigDash.", s2="Přejděte do <strong>{st} › {ga}</strong>.", s3="Klepněte na <strong>{da}</strong> a potvrďte.",
   owner="Pokud vlastníte domácnost, People se v ní vypne a všichni, které jste pozvali, ztratí přístup.",
   email="E-mailem", emailt="Napište na {mail} z e-mailové adresy, kterou se přihlašujete. Účet smažeme do 30 dnů.",
   dl="Co se smaže", dlt="Vaše e-mailová adresa, jméno, telefony, přihlášení, oznámení a vaše místo v každé domácnosti.",
   kept="Co se uchová a jak dlouho", k1="Vaše otevření bran, bez vašeho jména, po dobu 12 měsíců.",
   k2="Historie brány v hubu vlastníka domácnosti uchovává vaše jméno, dokud ho nevytlačí novější události (uchovává posledních 300).",
   k3="Po 30 dní nečitelná kopie (hash) vaší adresy, aby nové přihlášení do 30 dnů znovu vyžadovalo schválení vlastníka domácnosti.",
   k4="Šifrované zálohy serveru, nejvýše 30 dní.", k5="Záznamy o převodech vlastnictví a žádostech o podporu, které se vás týkají, bez vaší adresy, po dobu 24 měsíců.", k6="Záznam e-mailů, které vám poslala e-mailová služba (Resend), nejvýše 30 dní.", more="Více v {pp}.", pp="zásadách ochrany osobních údajů", ppf="Zásady ochrany osobních údajů"),
 'de': dict(title="Torzugangskonto löschen", desc="So löschst du dein ZigDash-Konto für den Torzugang, und was danach bleibt.",
   lead="Für das Konto, mit dem du dich anmeldest, um in ZigDash Tore zu öffnen ({ga}).", app="In der App",
   s1="Öffne ZigDash.", s2="Gehe zu <strong>{st} › {ga}</strong>.", s3="Tippe auf <strong>{da}</strong> und bestätige.",
   owner="Wenn dir ein Zuhause gehört, wird People dort ausgeschaltet und alle, die du eingeladen hast, verlieren den Zugang.",
   email="Per E-Mail", emailt="Schreib an {mail} von der E-Mail-Adresse, mit der du dich anmeldest. Wir löschen das Konto innerhalb von 30 Tagen.",
   dl="Was gelöscht wird", dlt="Deine E-Mail-Adresse, dein Name, deine Telefone, deine Anmeldungen, deine Mitteilungen und dein Platz in jedem Zuhause.",
   kept="Was bleibt, und wie lange", k1="Deine Toröffnungen, ohne deinen Namen, 12 Monate lang.",
   k2="Der Torverlauf auf dem Hub des Besitzers behält deinen Namen, bis neuere Ereignisse ihn verdrängen (die letzten 300 bleiben).",
   k3="30 Tage lang eine unkenntlich gemachte Kopie (Hash) deiner Adresse, damit eine neue Anmeldung innerhalb von 30 Tagen wieder die Zustimmung des Besitzers braucht.",
   k4="Verschlüsselte Sicherungen des Servers, bis zu 30 Tage.", k5="Aufzeichnungen über Besitzerwechsel und Supportanfragen, die dich betreffen, ohne deine Adresse, 24 Monate lang.", k6="Das Protokoll des E-Mail-Dienstes (Resend) über an dich gesendete E-Mails, bis zu 30 Tage.", more="Mehr in der {pp}.", pp="Datenschutzerklärung", ppf="Datenschutzerklärung"),
 'es': dict(title="Eliminar tu cuenta de puertas", desc="Cómo eliminar tu cuenta de acceso a puertas de ZigDash y qué se conserva después.",
   lead="Para la cuenta con la que inicias sesión para abrir puertas en ZigDash ({ga}).", app="En la app",
   s1="Abre ZigDash.", s2="Ve a <strong>{st} › {ga}</strong>.", s3="Toca <strong>{da}</strong> y confirma.",
   owner="Si eres dueño de un hogar, People se apaga allí y todas las personas que invitaste pierden el acceso.",
   email="Por correo", emailt="Escribe a {mail} desde la dirección con la que inicias sesión. Eliminamos la cuenta en un plazo de 30 días.",
   dl="Qué se elimina", dlt="Tu dirección de correo, tu nombre, tus teléfonos, tus sesiones, tus avisos y tu lugar en cada hogar.",
   kept="Qué se conserva y durante cuánto tiempo", k1="Tus aperturas de puertas, sin tu nombre, durante 12 meses.",
   k2="El historial de la puerta en el hub del dueño conserva tu nombre hasta que eventos más nuevos lo desplazan (guarda los últimos 300).",
   k3="Durante 30 días, una copia irreconocible (hash) de tu dirección, para que volver a iniciar sesión en esos 30 días necesite de nuevo la aprobación del dueño.",
   k4="Copias de seguridad cifradas del servidor, hasta 30 días.", k5="Registros de cambios de dueño y solicitudes de soporte sobre ti, sin tu dirección, durante 24 meses.", k6="El registro del servicio de correo (Resend) de los correos que te envió, hasta 30 días.", more="Más en la {pp}.", pp="política de privacidad", ppf="Política de privacidad"),
 'fr': dict(title="Supprimer votre compte portails", desc="Comment supprimer votre compte d'accès aux portails ZigDash, et ce qui est conservé ensuite.",
   lead="Pour le compte avec lequel vous vous connectez pour ouvrir des portails dans ZigDash ({ga}).", app="Dans l'app",
   s1="Ouvrez ZigDash.", s2="Allez dans <strong>{st} › {ga}</strong>.", s3="Touchez <strong>{da}</strong> et confirmez.",
   owner="Si vous êtes propriétaire d'un domicile, People s'y éteint et toutes les personnes que vous avez invitées perdent l'accès.",
   email="Par e-mail", emailt="Écrivez à {mail} depuis l'adresse avec laquelle vous vous connectez. Nous supprimons le compte sous 30 jours.",
   dl="Ce qui est supprimé", dlt="Votre adresse e-mail, votre nom, vos téléphones, vos connexions, vos notifications et votre place dans chaque domicile.",
   kept="Ce qui est conservé, et combien de temps", k1="Vos ouvertures de portail, sans votre nom, pendant 12 mois.",
   k2="L'historique du portail sur le hub du propriétaire garde votre nom jusqu'à ce que des événements plus récents le remplacent (il garde les 300 derniers).",
   k3="Pendant 30 jours, une copie brouillée de votre adresse, pour qu'une nouvelle connexion dans ces 30 jours demande à nouveau l'accord du propriétaire.",
   k4="Les sauvegardes chiffrées du serveur, jusqu'à 30 jours.", k5="Les traces des changements de propriétaire et des demandes d'assistance vous concernant, sans votre adresse, pendant 24 mois.", k6="Le journal du service d'e-mail (Resend) des e-mails qui vous ont été envoyés, jusqu'à 30 jours.", more="Plus de détails dans la {pp}.", pp="politique de confidentialité", ppf="Politique de confidentialité"),
 'it': dict(title="Elimina il tuo account cancelli", desc="Come eliminare il tuo account di accesso ai cancelli di ZigDash e cosa resta dopo.",
   lead="Per l'account con cui accedi per aprire i cancelli in ZigDash ({ga}).", app="Nell'app",
   s1="Apri ZigDash.", s2="Vai su <strong>{st} › {ga}</strong>.", s3="Tocca <strong>{da}</strong> e conferma.",
   owner="Se possiedi una casa, People lì si spegne e tutte le persone che hai invitato perdono l'accesso.",
   email="Via email", emailt="Scrivi a {mail} dall'indirizzo con cui accedi. Eliminiamo l'account entro 30 giorni.",
   dl="Cosa viene eliminato", dlt="Il tuo indirizzo email, il tuo nome, i tuoi telefoni, i tuoi accessi, le tue notifiche e il tuo posto in ogni casa.",
   kept="Cosa resta, e per quanto", k1="Le tue aperture dei cancelli, senza il tuo nome, per 12 mesi.",
   k2="La cronologia del cancello sull'hub del proprietario conserva il tuo nome finché eventi più recenti non lo sostituiscono (tiene gli ultimi 300).",
   k3="Per 30 giorni, una copia irriconoscibile (hash) del tuo indirizzo, così un nuovo accesso entro 30 giorni richiede di nuovo l'approvazione del proprietario.",
   k4="I backup cifrati del server, fino a 30 giorni.", k5="I registri dei passaggi di proprietà e delle richieste di assistenza che ti riguardano, senza il tuo indirizzo, per 24 mesi.", k6="Il registro del servizio email (Resend) delle email che ti sono state inviate, fino a 30 giorni.", more="Altro nell'{pp}.", pp="informativa sulla privacy", ppf="Informativa sulla privacy"),
 'nb': dict(title="Slett portkontoen din", desc="Slik sletter du ZigDash-kontoen for porttilgang, og hva som beholdes etterpå.",
   lead="For kontoen du logger inn med for å åpne porter i ZigDash ({ga}).", app="I appen",
   s1="Åpne ZigDash.", s2="Gå til <strong>{st} › {ga}</strong>.", s3="Trykk på <strong>{da}</strong> og bekreft.",
   owner="Hvis du eier et hjem, slås People av der, og alle du har invitert mister tilgangen.",
   email="På e-post", emailt="Skriv til {mail} fra e-postadressen du logger inn med. Vi sletter kontoen innen 30 dager.",
   dl="Hva som slettes", dlt="E-postadressen din, navnet ditt, telefonene dine, innloggingene dine, varslene dine og plassen din i hvert hjem.",
   kept="Hva som beholdes, og hvor lenge", k1="Portåpningene dine, uten navnet ditt, i 12 måneder.",
   k2="Portloggen på eierens hub beholder navnet ditt til nyere hendelser skyver det ut (de siste 300 beholdes).",
   k3="I 30 dager en uleselig kopi (hash) av adressen din, slik at ny innlogging innen 30 dager igjen trenger eierens godkjenning.",
   k4="Krypterte sikkerhetskopier av serveren, i opptil 30 dager.", k5="Opptegnelser om eierskifter og supporthenvendelser som gjelder deg, uten adressen din, i 24 måneder.", k6="E-posttjenestens (Resend) logg over e-poster sendt til deg, i opptil 30 dager.", more="Mer i {pp}.", pp="personvernerklæringen", ppf="Personvernerklæring"),
 'nl': dict(title="Je poortaccount verwijderen", desc="Zo verwijder je je ZigDash-account voor poorttoegang, en wat er daarna bewaard blijft.",
   lead="Voor het account waarmee je inlogt om poorten te openen in ZigDash ({ga}).", app="In de app",
   s1="Open ZigDash.", s2="Ga naar <strong>{st} › {ga}</strong>.", s3="Tik op <strong>{da}</strong> en bevestig.",
   owner="Als je eigenaar bent van een huis, gaat People daar uit en verliest iedereen die je hebt uitgenodigd de toegang.",
   email="Per e-mail", emailt="Schrijf naar {mail} vanaf het e-mailadres waarmee je inlogt. We verwijderen het account binnen 30 dagen.",
   dl="Wat wordt verwijderd", dlt="Je e-mailadres, je naam, je telefoons, je aanmeldingen, je meldingen en je plek in elk huis.",
   kept="Wat blijft bewaard, en hoe lang", k1="Je poortopeningen, zonder je naam, 12 maanden lang.",
   k2="De poortgeschiedenis op de hub van de eigenaar bewaart je naam tot nieuwere gebeurtenissen hem verdringen (de laatste 300 blijven).",
   k3="30 dagen lang een onleesbare kopie (hash) van je adres, zodat opnieuw inloggen binnen 30 dagen weer de goedkeuring van de eigenaar nodig heeft.",
   k4="Versleutelde back-ups van de server, tot 30 dagen.", k5="Vastleggingen van eigendomsoverdrachten en supportverzoeken over jou, zonder je adres, 24 maanden lang.", k6="Het logboek van de e-maildienst (Resend) van e-mails die naar je zijn gestuurd, tot 30 dagen.", more="Meer in het {pp}.", pp="privacybeleid", ppf="Privacybeleid"),
 'pl': dict(title="Usuń konto do bram", desc="Jak usunąć konto dostępu do bram w ZigDash i co zostaje potem.",
   lead="Dla konta, którym logujesz się, aby otwierać bramy w ZigDash ({ga}).", app="W aplikacji",
   s1="Otwórz ZigDash.", s2="Przejdź do <strong>{st} › {ga}</strong>.", s3="Stuknij <strong>{da}</strong> i potwierdź.",
   owner="Jeśli jesteś właścicielem domu, People się tam wyłącza, a wszyscy zaproszeni przez ciebie tracą dostęp.",
   email="E-mailem", emailt="Napisz na {mail} z adresu, którym się logujesz. Usuniemy konto w ciągu 30 dni.",
   dl="Co zostaje usunięte", dlt="Twój adres e-mail, imię, telefony, logowania, powiadomienia i twoje miejsce w każdym domu.",
   kept="Co zostaje i na jak długo", k1="Twoje otwarcia bram, bez twojego imienia, przez 12 miesięcy.",
   k2="Historia bramy na hubie właściciela zachowuje twoje imię, dopóki nowsze zdarzenia go nie wyprą (zachowuje ostatnie 300).",
   k3="Przez 30 dni nieczytelna kopia (skrót) twojego adresu, aby ponowne logowanie w ciągu 30 dni znów wymagało zgody właściciela.",
   k4="Zaszyfrowane kopie zapasowe serwera, do 30 dni.", k5="Zapisy przekazań własności i zgłoszeń do pomocy dotyczących ciebie, bez twojego adresu, przez 24 miesiące.", k6="Dziennik usługi e-mail (Resend) z wiadomościami wysłanymi do ciebie, do 30 dni.", more="Więcej w {pp}.", pp="polityce prywatności", ppf="Polityka prywatności"),
 'pt': dict(title="Excluir sua conta de portões", desc="Como excluir sua conta de acesso a portões do ZigDash e o que fica guardado depois.",
   lead="Para a conta com que você entra para abrir portões no ZigDash ({ga}).", app="No app",
   s1="Abra o ZigDash.", s2="Vá em <strong>{st} › {ga}</strong>.", s3="Toque em <strong>{da}</strong> e confirme.",
   owner="Se você é dono de uma casa, o People é desligado nela e todos que você convidou perdem o acesso.",
   email="Por e-mail", emailt="Escreva para {mail} a partir do endereço com que você entra. Excluímos a conta em até 30 dias.",
   dl="O que é excluído", dlt="Seu endereço de e-mail, seu nome, seus telefones, suas sessões, seus avisos e seu lugar em cada casa.",
   kept="O que fica guardado, e por quanto tempo", k1="Suas aberturas de portão, sem seu nome, por 12 meses.",
   k2="O histórico do portão no hub do dono guarda seu nome até que eventos mais novos o substituam (guarda os últimos 300).",
   k3="Por 30 dias, uma cópia embaralhada do seu endereço, para que entrar de novo nesses 30 dias precise outra vez da aprovação do dono.",
   k4="Backups criptografados do servidor, por até 30 dias.", k5="Registros de mudanças de dono e pedidos de suporte sobre você, sem seu endereço, por 24 meses.", k6="O registro do serviço de e-mail (Resend) dos e-mails enviados a você, por até 30 dias.", more="Mais na {pp}.", pp="política de privacidade", ppf="Política de privacidade"),
 'ru': dict(title="Удаление аккаунта для ворот", desc="Как удалить аккаунт доступа к воротам в ZigDash и что сохраняется после этого.",
   lead="Для аккаунта, с которым вы входите, чтобы открывать ворота в ZigDash ({ga}).", app="В приложении",
   s1="Откройте ZigDash.", s2="Перейдите в <strong>{st} › {ga}</strong>.", s3="Нажмите <strong>{da}</strong> и подтвердите.",
   owner="Если вы владелец дома, People там выключается, и все, кого вы пригласили, теряют доступ.",
   email="По почте", emailt="Напишите на {mail} с адреса, с которым вы входите. Мы удалим аккаунт в течение 30 дней.",
   dl="Что удаляется", dlt="Ваш адрес почты, имя, телефоны, входы, уведомления и ваше место в каждом доме.",
   kept="Что сохраняется и как долго", k1="Ваши открытия ворот, без вашего имени, 12 месяцев.",
   k2="История ворот на хабе владельца хранит ваше имя, пока его не вытеснят новые события (хранятся последние 300).",
   k3="30 дней — нечитаемая копия (хеш) вашего адреса, чтобы повторный вход в течение 30 дней снова требовал одобрения владельца.",
   k4="Зашифрованные резервные копии сервера, до 30 дней.", k5="Записи о передаче владения и обращениях в поддержку, касающиеся вас, без вашего адреса, 24 месяца.", k6="Журнал почтового сервиса (Resend) с письмами, отправленными вам, до 30 дней.", more="Подробнее в {pp}.", pp="политике конфиденциальности", ppf="Политика конфиденциальности"),
 'sv': dict(title="Radera ditt grindkonto", desc="Så raderar du ditt ZigDash-konto för grindåtkomst, och vad som sparas efteråt.",
   lead="För kontot du loggar in med för att öppna grindar i ZigDash ({ga}).", app="I appen",
   s1="Öppna ZigDash.", s2="Gå till <strong>{st} › {ga}</strong>.", s3="Tryck på <strong>{da}</strong> och bekräfta.",
   owner="Om du äger ett hem stängs People av där och alla du har bjudit in förlorar åtkomsten.",
   email="Via e-post", emailt="Skriv till {mail} från e-postadressen du loggar in med. Vi raderar kontot inom 30 dagar.",
   dl="Vad som raderas", dlt="Din e-postadress, ditt namn, dina telefoner, dina inloggningar, dina aviseringar och din plats i varje hem.",
   kept="Vad som sparas, och hur länge", k1="Dina grindöppningar, utan ditt namn, i 12 månader.",
   k2="Grindhistoriken på ägarens hubb behåller ditt namn tills nyare händelser trycker ut det (de senaste 300 sparas).",
   k3="I 30 dagar en oläslig kopia (hash) av din adress, så att en ny inloggning inom 30 dagar åter behöver ägarens godkännande.",
   k4="Krypterade säkerhetskopior av servern, i upp till 30 dagar.", k5="Uppgifter om ägarbyten och supportärenden som gäller dig, utan din adress, i 24 månader.", k6="E-posttjänstens (Resend) logg över e-post som skickats till dig, i upp till 30 dagar.", more="Mer i {pp}.", pp="integritetspolicyn", ppf="Integritetspolicy"),
}
def url(l): return 'https://zigdash.app/delete-account/' + ('' if l == 'en' else f'{l}/')
def path(l): return '/delete-account/' + ('' if l == 'en' else f'{l}/')
POLICY = 'https://github.com/giladtamam/zigdash/blob/main/store/PRIVACY.md'
for l in LANGS:
    t = T[l]
    arb = json.load(open(os.path.join(root, f'lib/l10n/app_{l}.arb')))
    st, ga, da = arb['navSettings'], arb['peopleGateAccess'], arb['peopleDeleteAccount']
    mail = '<a href="mailto:support@zigdash.app?subject=Delete%20my%20gate%20account">support@zigdash.app</a>'
    alts = '\n'.join(f'<link rel="alternate" hreflang="{x}" href="{url(x)}">' for x in LANGS)
    langs = ' · '.join(NAMES[x] if x == l else f'<a href="{path(x)}" hreflang="{x}" lang="{x}">{NAMES[x]}</a>' for x in LANGS)
    dir_ = ' dir="rtl"' if l == 'he' else ''
    html = f'''<!DOCTYPE html>
<html lang="{l}"{dir_}>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{t["title"]} · ZigDash</title>
<meta name="description" content="{t["desc"]}">
<link rel="canonical" href="{url(l)}">
{alts}
<link rel="alternate" hreflang="x-default" href="{url('en')}">
<meta name="referrer" content="no-referrer">
<link rel="icon" href="/assets/icon.png">
<link rel="stylesheet" href="/assets/site.css">
<!-- No script and no counter: /delete-account/* has a strict CSP (landing/_headers).
     Made by a generator (people-release A7); the UI words come from lib/l10n/app_{l}.arb. -->
</head>
<body>
<header>
  <a class="brand" href="/"><img src="/assets/icon.png" alt=""> ZigDash</a>
</header>
<main>
<article class="doc">
<p class="note">{langs}</p>
<h1>{t["title"]}</h1>
<p class="lead">{t["lead"].format(ga=ga)}</p>

<h2>{t["app"]}</h2>
<ol>
  <li>{t["s1"]}</li>
  <li>{t["s2"].format(st=st, ga=ga)}</li>
  <li>{t["s3"].format(da=da)}</li>
</ol>
<p>{t["owner"]}</p>

<h2>{t["email"]}</h2>
<p>{t["emailt"].format(mail=mail)}</p>

<h2>{t["dl"]}</h2>
<p>{t["dlt"]}</p>

<h2>{t["kept"]}</h2>
<ul>
  <li>{t["k1"]}</li>
  <li>{t["k2"]}</li>
  <li>{t["k3"]}</li>
  <li>{t["k4"]}</li>
  <li>{t["k5"]}</li>
  <li>{t["k6"]}</li>
</ul>

<p>{t["more"].format(pp=f'<a href="{POLICY}#gate-access-for-people-from-312">{t["pp"]}</a>')}</p>
</article>
</main>
<footer>
  <p>© 2026 ZigDash · <a href="{POLICY}">{t["ppf"]}</a> · <a href="mailto:support@zigdash.app">support@zigdash.app</a></p>
</footer>
</body>
</html>
'''
    out = os.path.join(root, 'landing/delete-account', '' if l == 'en' else l, 'index.html')
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, 'w').write(html)
print('wrote', len(LANGS))
