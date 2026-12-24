// RAZOM · Teil 118: welche Namensänderungen der Bot selbst bestätigt
import { test } from "node:test";
import assert from "node:assert/strict";
import { nameVerdict } from "../../supabase/functions/_shared/pcr_rules.ts";
const safe = [["Mykola Fedorins", "Mykola Fedorinskyi"], ["Olga Petrenko", "Olha Petrenko"], ["Ольга Петренко", "Olha Petrenko"], ["Yulia Kovalenko", "Iuliia Kovalenko"], ["Olena", "Olena Petrenko"], ["Petrenko Olena", "Olena Petrenko"],
  ["Olena Petrenko", "Olena Maria Petrenko"], ["Anna Muller", "Anna Müller"], ["Olena Petrenko-Schmidt", "Olena Petrenko"], ["Oleksandr Shevchenko", "Oleksander Shevchenko"], ["Микола Щербак", "Mykola Shcherbak"], ["Юлія Коваленко", "Yuliya Kovalenko"]];
const ask = [["Mykola Fedorinskyi", "Mykola Fedorinskyi-Test"], ["Olena Petrenko", "Olena Schmidt"], ["Olena Petrenko", "Iryna Petrenko"], ["Dina Petrenko", "Nina Petrenko"], ["Olena Petrenko", "Ivan Bondar"], ["Olena Petrenko", "Олена Петренко"],
  ["Olena Petrenko", "Olena"], ["Olena Petrenko", "Olena Petrenkooo"], ["Olena Petrenko", "Olena Asdf"], ["Olena", "Iryna Bondar"], ["Olena Petrenko", "Olena P"]];
for (const [a, b] of safe) test(`automatisch: ${a} → ${b}`, () => assert.equal(nameVerdict(a, b), ""));
for (const [a, b] of ask) test(`an den Admin: ${a} → ${b}`, () => assert.notEqual(nameVerdict(a, b), ""));
