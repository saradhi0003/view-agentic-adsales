import re, sys, shutil
from pathlib import Path
root = Path(sys.argv[1])
for obj in ("Campaign", "CampaignMember"):
    shutil.rmtree(root / "main/default/objects" / obj, ignore_errors=True)
block = re.compile(r"\n\s*<(fieldPermissions|objectPermissions)>(?:(?!</\1>).)*<(field|object)>Campaign(Member)?\.[^<]*</\2>(?:(?!</\1>).)*</\1>"
                   r"|\n\s*<objectPermissions>(?:(?!</objectPermissions>).)*<object>Campaign(Member)?</object>(?:(?!</objectPermissions>).)*</objectPermissions>", re.S)
for ps in (root / "main/default/permissionsets").glob("*.xml"):
    t = ps.read_text()
    t2, n = block.subn("", t)
    ps.write_text(t2)
    print(ps.name, "removed", n)
