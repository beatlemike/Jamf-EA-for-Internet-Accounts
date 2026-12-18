#!/bin/zsh --no-rcs

####################################################################################################
#
# Jamf EA Internet Accounts
#
####################################################################################################
#
# Description
#
#   Reads each local user's Accounts database and reports the accounts that show up in
#   System Settings > Internet Accounts, one per line, as "user: Type - username".
#   Service accounts (Mail, Contacts, Calendar) are rolled up under their parent account.
#
#   NOTE: Runs as root and reads from disk. No logged-in user session is required.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Do The Thing
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Global Variables
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Final text returned to Jamf, one account per line
result=""

# Keeps track of lines already added so nothing shows up twice
typeset -A seen

# Matches UUID-looking values
uuid_pattern='^[0-9A-Fa-f]{8}-([0-9A-Fa-f]{4}-){3}[0-9A-Fa-f]{12}$'

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Functions
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Converts a raw account type (like com.apple.account.CalDAV) into the name shown in System Settings
# Anything not listed returns nothing, which removes internal Apple account types
friendlyType() {
  local type="${${1##*.}:l}"

  case "$type" in
    appleaccount|idms )                      echo "iCloud" ;;
    itunesstore )                            echo "iTunes Store" ;;
    imap|pop )                               echo "Mail" ;;
    smtp )                                   echo "Mail (SMTP)" ;;
    carddav )                                echo "Contacts" ;;
    caldav )                                 echo "Calendar" ;;
    exchange|eas|activesync )                echo "Exchange" ;;
    office365|microsoft365|o365|ms365 )      echo "Microsoft 365" ;;
    google|googleaccount|comgoogle* )        echo "Google" ;;
    yahoo|yahooaccount )                     echo "Yahoo" ;;
    aol|aolaccount )                         echo "AOL" ;;
    linkedin|linkedinaccount )               echo "LinkedIn" ;;
    facebook|facebookaccount )               echo "Facebook" ;;
    * )                                      echo "" ;;
  esac
}

# Returns true for service accounts that get rolled up under a parent account
isSubordinate() {
  case "$1" in
    "Mail"|"Mail (SMTP)"|"Contacts"|"Calendar" ) return 0 ;;
  esac
  return 1
}

# Returns true for rows that should not be reported (not allowlisted, blank, placeholder, or UUID)
shouldSkip() {
  local label="$1"
  local name="$2"

  [[ -z "$label" ]] && return 0
  [[ -z "$name" || "${name:l}" == (local|none) ]] && return 0
  [[ "$name" =~ $uuid_pattern ]] && return 0

  return 1
}

# Adds one line to the result, skipping duplicates
addResult() {
  local line="$1"

  [[ -n "${seen[$line]}" ]] && return 0
  seen[$line]=1

  if [[ -z "$result" ]]; then
    result="$line"
  else
    result+=$'\n'"$line"
  fi
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Main
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Loop through local users (UID 501 and up)
for user in ${(f)"$(dscl . -list /Users UniqueID 2>/dev/null | awk '$2 >= 501 {print $1}')"}; do

  # Skip shared and system/service users
  case "$user" in
    Shared|root|daemon|nobody|_* ) continue ;;
  esac

  # Find the user's home folder
  home=$(dscl . -read "/Users/$user" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
  [[ -z "$home" || ! -d "$home" ]] && continue

  # Find the Accounts database (Accounts3, Accounts4, etc.)
  db=$(find "$home/Library/Accounts" -maxdepth 1 -type f -name 'Accounts*.sqlite' 2>/dev/null | head -n 1)
  [[ -z "$db" || ! -r "$db" ]] && continue

  # Skip databases that are corrupt
  [[ "$(sqlite3 "$db" "PRAGMA quick_check;" 2>/dev/null | head -n 1)" == "ok" ]] || continue

  # Collect every account row: primary key, raw type, username, and parent account
  typeset -A pk_label pk_name pk_parent
  pk_label=() ; pk_name=() ; pk_parent=()
  pks=()

  query="SELECT a.Z_PK, t.ZIDENTIFIER,
    COALESCE(NULLIF(a.ZUSERNAME,''), NULLIF(a.ZACCOUNTDESCRIPTION,''), NULLIF(a.ZIDENTIFIER,''), ''),
    COALESCE(a.ZPARENTACCOUNT,'')
    FROM ZACCOUNT a LEFT JOIN ZACCOUNTTYPE t ON t.Z_PK = a.ZACCOUNTTYPE;"

  while IFS='|' read -r pk rawtype rawname parentpk; do
    [[ -z "$rawtype" ]] && continue
    pk_label[$pk]="$(friendlyType "$rawtype")"
    pk_name[$pk]="$rawname"
    pk_parent[$pk]="$parentpk"
    pks+=("$pk")
  done < <(sqlite3 -separator '|' "$db" "$query" 2>/dev/null)

  # Report top-level accounts; skip service accounts that belong to a top-level parent
  for pk in "${pks[@]}"; do
    label="${pk_label[$pk]}"
    name="${pk_name[$pk]}"

    shouldSkip "$label" "$name" && continue

    if isSubordinate "$label"; then
      parentpk="${pk_parent[$pk]}"
      parentlabel="${pk_label[$parentpk]}"

      # No parent listed, or the parent is a top-level account
      [[ -z "$parentpk" ]] && continue
      [[ -n "$parentlabel" ]] && ! isSubordinate "$parentlabel" && continue
    fi

    addResult "$user: $label - $name"
  done

done

# Nothing found
[[ -z "$result" ]] && result="No Internet Accounts found."

####################################################################################################
#
# Exit
#
####################################################################################################

echo "<result>${result}</result>"
