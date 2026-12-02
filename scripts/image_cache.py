"""Recognize digest-equivalent docker-load images without trusting local tags."""
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import subprocess


def fingerprint(image,fields):
    payload={'os':image['Os'],'architecture':image['Architecture'],
             'layers':image['RootFS']['Layers'],
             'config':{k:image['Config'].get(k) for k in fields}}
    return hashlib.sha256(json.dumps(payload,sort_keys=True,separators=(',',':')).encode()).hexdigest()


@lru_cache(maxsize=1)
def inventory():
    ids=subprocess.check_output(['docker','image','ls','--no-trunc','--quiet'],text=True).split()
    if not ids:return []
    return json.loads(subprocess.check_output(['docker','image','inspect',*sorted(set(ids))],text=True))


def find_verified_image(reference):
    path=Path(__file__).resolve().parents[1]/'sources/image-content.lock.json'
    if not path.exists():return None
    spec=next((row for row in json.loads(path.read_text()) if row['reference']==reference),None)
    if spec is None:return None
    for image in inventory():
        if fingerprint(image,spec['fields'])==spec['fingerprint']:return image['Id']
    return None
