#!/bin/zsh
# 从内置 XML 生成空白 Word 文档，避免旧压缩包里残留文件。
set -euo pipefail
cd "${0:A:h}/templates/word"
mkdir -p ../../../Agent/Templates
rm -f ../../../Agent/Templates/Blank.docx
zip -X -q ../../../Agent/Templates/Blank.docx '[Content_Types].xml' _rels/.rels word/document.xml word/_rels/document.xml.rels word/settings.xml
