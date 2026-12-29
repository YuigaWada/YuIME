#!/bin/bash
set -eu
mkdir -p .build/data
cd .build/data
get() {
    if [[ ! -s $2 ]]; then
        curl --connect-timeout 10 --max-time 120 --retry 3 -fsSL "$1" -o "$2.tmp"
        mv "$2.tmp" "$2"
    fi
}
rev=83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb
if [[ ! -s Mozc-LICENSE ]]; then
    get "https://codeload.github.com/google/mozc/tar.gz/$rev" ../mozc.tar.gz
    tar xzf ../mozc.tar.gz -C .. "mozc-$rev/LICENSE" "mozc-$rev/src/data/dictionary_oss" "mozc-$rev/src/data/preedit/romanji-hiragana.tsv"
    cp ../mozc-$rev/src/data/dictionary_oss/{README.txt,dictionary0?.txt,connection_single_column.txt} .
    cp ../mozc-$rev/src/data/preedit/romanji-hiragana.tsv roman.tsv
    cp ../mozc-$rev/LICENSE Mozc-LICENSE
fi
get https://raw.githubusercontent.com/nuskey8/ZenzInfer/v0.1.0/LICENSE ZenzInfer-LICENSE
get https://huggingface.co/Miwa-Keita/zenz-v3.5-xsmall-gguf/resolve/3f1dd14ab8e172e9be09ed02b9772678b9b5705a/ggml-model-Q8_0.gguf ../model.gguf
echo '47267b1158ef284d6b1229afd96c66ac6e1c520c41f73219792c49c9381df64b  ../model.gguf' | shasum -a 256 -c -
ln -sf ../model.gguf model.gguf

emoji_rev=e77759c296ed37beb0dbd63908b43d8619509c6d
emoji_base="https://raw.githubusercontent.com/iamcal/emoji-data/$emoji_rev"
get "$emoji_base/emoji.json" "../emoji-$emoji_rev.json"
get "$emoji_base/LICENSE" emoji-data-LICENSE
echo "8736d721991e48c41c57acc46b65e5d32258a45e4bcdebcc6012f420f81e775d  ../emoji-$emoji_rev.json" | shasum -a 256 -c -
python3 ../../scripts/emoji.py "../emoji-$emoji_rev.json" emoji.tsv
