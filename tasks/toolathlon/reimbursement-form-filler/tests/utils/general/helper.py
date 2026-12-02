import re

def normalize_str(xstring):
    # remove punctuation and whitespace and lowercase
    return re.sub(r'[^\w]', '', xstring).lower().strip()
