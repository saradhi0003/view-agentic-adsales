#!/usr/bin/env python3
"""Offline checks for the Salesforce metadata. This is not a deploy.

It parses every XML file, checks custom objects and field names, and checks
that permission sets only mention fields that exist in the repo. CPQ-only
fields must stay under force-app/cpq.
"""

from __future__ import annotations

import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NS = {"md": "http://soap.sforce.com/2006/04/metadata"}
PACKAGES = [ROOT / "force-app" / "main", ROOT / "force-app" / "cpq", ROOT / "force-app" / "agentforce", ROOT / "force-app" / "rc"]


def local(tag: str) -> str:
    return tag.split("}", 1)[-1]


def text(node: ET.Element, name: str) -> str:
    found = node.find(f"md:{name}", NS)
    return (found.text or "").strip() if found is not None else ""


def main() -> int:
    errors: list[str] = []
    xml_files = [path for package in PACKAGES for path in package.rglob("*.xml")]
    if not xml_files:
        errors.append("no metadata XML found")
    fields: dict[str, Path] = {}
    objects: dict[str, Path] = {}
    for path in xml_files:
        try:
            tree = ET.parse(path)
        except ET.ParseError as exc:
            errors.append(f"{path}: {exc}")
            continue
        root = tree.getroot()
        kind = local(root.tag)
        relative = path.relative_to(ROOT).as_posix()
        if kind == "CustomObject":
            api = path.parent.name
            objects[api] = path
            if api.endswith("__mdt"):
                # Custom metadata types: the org rejects deploymentStatus, sharingModel and nameField.
                for required in ("label", "pluralLabel"):
                    if not text(root, required):
                        errors.append(f"{relative} missing {required}")
                continue
            for required in ("deploymentStatus", "label", "pluralLabel", "sharingModel"):
                if not text(root, required):
                    errors.append(f"{relative} missing {required}")
            if root.find("md:nameField", NS) is None:
                errors.append(f"{relative} missing nameField")
        elif kind == "CustomField":
            full_name = text(root, "fullName")
            expected_name = path.name.removesuffix(".field-meta.xml")
            if full_name != expected_name:
                errors.append(f"{relative} fullName {full_name} != {path.stem}")
            object_api = path.parents[1].name
            fields[f"{object_api}.{full_name}"] = path
            if text(root, "type") == "Lookup":
                if not text(root, "referenceTo") or not text(root, "relationshipName"):
                    errors.append(f"{relative} lookup is missing referenceTo or relationshipName")
        if "force-app/main/" in relative and "SBQQ__" in path.read_text(encoding="utf-8"):
            errors.append(f"{relative} mentions SBQQ inside force-app/main")

    relationships: dict[tuple[str, str], str] = {}
    for api, path in fields.items():
        root = ET.parse(path).getroot()
        if text(root, "type") != "Lookup":
            continue
        key = (text(root, "referenceTo"), text(root, "relationshipName"))
        if key in relationships:
            errors.append(f"duplicate relationship {key[1]} on {key[0]}: {relationships[key]} and {api}")
        relationships[key] = api

    for path in xml_files:
        root = ET.parse(path).getroot()
        if local(root.tag) != "PermissionSet":
            continue
        in_main = "force-app/main/" in path.as_posix()
        for node in root.findall("md:fieldPermissions", NS):
            field = text(node, "field")
            if field not in fields:
                errors.append(f"{path.relative_to(ROOT)} grants {field}, which has no field file")
                continue
            if in_main and "force-app/main/" not in fields[field].as_posix():
                errors.append(f"{path.relative_to(ROOT)} grants {field}, which is outside force-app/main")
        for node in root.findall("md:objectPermissions", NS):
            object_api = text(node, "object")
            if object_api.endswith("__c") and not object_api.startswith("SBQQ__") and not object_api.startswith("sbaa__"):
                if object_api not in objects:
                    errors.append(f"object permission {object_api} has no CustomObject file")

    for class_path in (ROOT / "force-app" / "main" / "default" / "classes").glob("*.cls"):
        if class_path.name.endswith("Test.cls"):
            if "@IsTest" not in class_path.read_text(encoding="utf-8"):
                errors.append(f"{class_path.name} is named like a test but has no @IsTest")
            continue
        test_path = class_path.with_name(class_path.stem + "Test.cls")
        if not test_path.exists():
            errors.append(f"{class_path.name} has no {test_path.name}")
        meta = class_path.with_name(class_path.name + "-meta.xml")
        if not meta.exists():
            errors.append(f"{class_path.name} has no meta xml")

    project = (ROOT / "sfdx-project.json").read_text(encoding="utf-8")
    for folder in ("force-app/main", "force-app/cpq", "force-app/agentforce"):
        if folder not in project:
            errors.append(f"sfdx-project.json does not list {folder}")
        if not (ROOT / folder).is_dir():
            errors.append(f"missing {folder}")

    cpq_objects = ROOT / "force-app" / "cpq" / "default" / "objects"
    for meta in cpq_objects.glob("*/*.object-meta.xml"):
        errors.append(f"CPQ package should not redefine {meta}")

    if errors:
        print("\n".join(errors))
        return 1
    print(f"Metadata OK ({len(xml_files)} XML files, {len(fields)} fields, {len(objects)} custom objects).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
