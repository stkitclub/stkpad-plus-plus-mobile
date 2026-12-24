import '../constants/app_brand.dart';
import '../syntax/language_spec.dart';

/// Built-in starter boilerplate templates for quick coding on mobile.
class CodeSnippets {
  CodeSnippets._();

  static String templateFor(CodeLanguage language) {
    switch (language) {
      case CodeLanguage.python:
        return '''#!/usr/bin/env python3
# STKPad++ Mobile — IT Club STK

def main() -> None:
    print("Texnologiya hər kəs üçün!")

if __name__ == "__main__":
    main()
''';
      case CodeLanguage.html:
        return '''<!DOCTYPE html>
<html lang="az">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>STKPad++ Page</title>
  <style>
    body {
      font-family: system-ui, sans-serif;
      background: #000B26;
      color: #F7F8FC;
      padding: 24px;
    }
    h1 { color: #4BC8FE; }
  </style>
</head>
<body>
  <h1>IT Club — STK</h1>
  <p>Texnologiya hər kəs üçün!</p>
</body>
</html>
''';
      case CodeLanguage.css:
        return ''':root {
  --navy: #000B26;
  --blue: #0071FE;
  --light-blue: #4BC8FE;
  --off-white: #F7F8FC;
}

body {
  margin: 0;
  background: var(--navy);
  color: var(--off-white);
  font-family: system-ui, sans-serif;
}
''';
      case CodeLanguage.javascript:
        return '''// STKPad++ Mobile — JavaScript template
const club = "IT Club STK";

function greet(name = club) {
  console.log(`Hello from \${name}!`);
}

greet();
''';
      case CodeLanguage.typescript:
        return '''// STKPad++ Mobile — TypeScript template
interface ClubInfo {
  name: string;
  slogan: string;
}

const info: ClubInfo = {
  name: "IT Club STK",
  slogan: "Texnologiya hər kəs üçün!",
};

console.log(info.name, "—", info.slogan);
''';
      case CodeLanguage.c:
        return '''#include <stdio.h>

int main(void) {
    printf("Texnologiya her kes ucun!\\n");
    return 0;
}
''';
      case CodeLanguage.cpp:
        return '''#include <iostream>
#include <string>

int main() {
    std::string slogan = "Texnologiya her kes ucun!";
    std::cout << slogan << std::endl;
    return 0;
}
''';
      case CodeLanguage.java:
        return '''public class Main {
    public static void main(String[] args) {
        System.out.println("Texnologiya her kes ucun!");
    }
}
''';
      case CodeLanguage.csharp:
        return '''using System;

class Program {
    static void Main() {
        Console.WriteLine("Texnologiya her kes ucun!");
    }
}
''';
      case CodeLanguage.php:
        return '''<?php
declare(strict_types=1);

\$club = "IT Club STK";
echo "Hello from {\$club}!\\n";
''';
      case CodeLanguage.sql:
        return '''-- STKPad++ Mobile — SQL template
CREATE TABLE IF NOT EXISTS members (
    id INTEGER PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    role VARCHAR(60) DEFAULT 'Member'
);

SELECT id, full_name, role
FROM members
ORDER BY id ASC;
''';
      case CodeLanguage.json:
        return '''{
  "app": "STKPad++ Mobile",
  "owner": "IT Club STK",
  "slogan": "Texnologiya hər kəs üçün!",
  "version": "${AppBrand.appVersion}"
}
''';
      case CodeLanguage.xml:
        return '''<?xml version="1.0" encoding="UTF-8"?>
<project name="STKPad++">
  <owner>IT Club STK</owner>
  <slogan>Texnologiya hər kəs üçün!</slogan>
</project>
''';
      case CodeLanguage.markdown:
        return '''# STKPad++ Mobile

> **Texnologiya hər kəs üçün!**

## Features
- Multi-tab code editor
- Syntax highlighting for 15+ languages
- Offline Markdown & HTML preview
''';
      case CodeLanguage.yaml:
        return '''app: STKPad++ Mobile
owner: IT Club STK
slogan: "Texnologiya hər kəs üçün!"
themes:
  - dark
  - light
  - amoled
  - monokai
  - dracula
''';
      case CodeLanguage.bash:
        return '''#!/usr/bin/env bash
set -euo pipefail

echo "IT Club STK — Texnologiya hər kəs üçün!"
''';
      case CodeLanguage.plainText:
        return '';
    }
  }
}
