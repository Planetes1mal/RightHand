#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/templates/word"
mkdir -p ../../../Agent/Templates
rm -f ../../../Agent/Templates/Blank.docx
zip -X -q ../../../Agent/Templates/Blank.docx '[Content_Types].xml' _rels/.rels word/document.xml word/_rels/document.xml.rels word/settings.xml
