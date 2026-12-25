#! /usr/bin/env nix-shell
#! nix-shell -i fish -p fish curl jq hostname util-linux icu

set JF_ADDR https://watch.in.froggo.garden
set LIBRARY_NAME Music
set DEVICE_ID wowsuchuniqueid
set NUM_NEW_SONGS 50
set NUM_FAV_SONGS 1000
set NUM_RDM_SONGS 700
set BITRATE 96000 # 96000 starts being crunchy, but still acceptable for on-the-go listening with lots of background noise. Also I need to fit everything onto a 2GB MP3 player.
set TARGET_DIR "$(lsblk /dev/disk/by-label/MP3 -n -o MOUNTPOINTS)"

#============================================

set VERSION 1.0.1

set CURL_BASE_ARGS -s -H "User-Agent: jellyfin->mp3player/$VERSION"
set AUTHORIZATION_STRING "MediaBrowser Client=\"Jellyfin->MP3Player\", Device=\"$(hostname)\", DeviceId=\"$DEVICE_ID\", Version=\"$VERSION\""
set CURL_ARGS $CURL_BASE_ARGS -H "Authorization: $AUTHORIZATION_STRING"

if ! test -d "$TARGET_DIR"
  echo "TARGET_DIR doesn't exist"
  exit 1
end

if test -e ./token
  set AUTH_TOKEN "$(cat token)"
else
  echo "No auth token found!"
  set QC_SECRET $(curl $CURL_ARGS "$JF_ADDR/QuickConnect/Initiate" -X POST | jq -r .Secret)

  echo "Quick Connect pin: $(curl $CURL_ARGS "$JF_ADDR/QuickConnect/Connect?Secret=$QC_SECRET" -X GET | jq -r .Code)"

  while test "$(curl $CURL_ARGS "$JF_ADDR/QuickConnect/Connect?Secret=$QC_SECRET" -X GET | jq -r .Authenticated)" = "false"
    sleep 2
  end

  set AUTH_TOKEN "$(curl $CURL_ARGS "$JF_ADDR/Users/AuthenticateWithQuickConnect" -X POST -H 'Content-Type: application/json' | jq -r .AccessToken)"
  echo "$AUTH_TOKEN" > ./token
end

set CURL_ARGS $CURL_BASE_ARGS -H "Authorization: $AUTHORIZATION_STRING, Token=\"$AUTH_TOKEN\""

set LIBRARY_ID "$(curl $CURL_ARGS "$JF_ADDR/Items" | jq -r ".Items[] | select(.Name==\"$LIBRARY_NAME\").Id")"

for i in \
$(curl $CURL_ARGS "$JF_ADDR/Items?parentId=$LIBRARY_ID&includeItemTypes=Audio&limit=$NUM_NEW_SONGS&sortBy=DateCreated&sortOrder=Descending" | jq -c .Items[]) \
$(curl $CURL_ARGS "$JF_ADDR/Items?parentId=$LIBRARY_ID&includeItemTypes=Audio&limit=$NUM_FAV_SONGS&sortBy=PlayCount&sortOrder=Descending&filters=IsFavorite" | jq -c .Items[]) \
$(curl $CURL_ARGS "$JF_ADDR/Items?parentId=$LIBRARY_ID&includeItemTypes=Audio&limit=$NUM_RDM_SONGS&sortBy=Random" | jq -c .Items[])
  if contains "$(echo $i | jq -r .Id)" $prev_ids
    echo "skipping $(echo $i | jq -r .Name) (double)"
  else
  set prev_ids $prev_ids $(echo $i | jq -r .Id)
  echo "downloading $(echo $i | jq -r .Name)"
  set TARGET_FILE $(echo "$(echo $i | jq -r .AlbumArtist | string replace '/' '_' )/$(echo $i | jq -r .Album | string replace '/' '_' )/$(echo $i | jq -r .Name | string replace '/' '_' ).mp3" | uconv -i -x 'Any-Latin; ASCII' | tr '\\:*?<>|"' '_')
  set TARGET_FILE_FULL_PATH "$TARGET_DIR/$TARGET_FILE"
  mkdir -p "$(dirname "$TARGET_FILE_FULL_PATH")"
  curl $CURL_ARGS "$JF_ADDR/Audio/$(echo $i | jq -r .Id)/stream?container=mp3&audioCodec=mp3&audioBitrate=$BITRATE" -o "$TARGET_FILE_FULL_PATH"
  end
end
