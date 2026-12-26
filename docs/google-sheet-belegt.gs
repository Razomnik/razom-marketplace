/**
 * RAZOM · проверка занятости по Google Таблице (Teil 133)
 *
 * Установка:
 *  1. Откройте таблицу с терминами → «Расширения» → «Apps Script», вставьте этот код вместо всего, что там есть.
 *  2. Заполните настройки ниже: SHEET (имя листа) и KEY (придумайте длинный пароль из латинских букв и цифр).
 *  3. «Начать развертывание» → «Новое развертывание» → тип «Веб-приложение».
 *     «Запуск от имени»: Я. «У кого есть доступ»: Все. Подтвердите доступ и скопируйте URL (заканчивается на /exec).
 *  4. В Supabase → Edge Functions → Secrets добавьте GOOGLE_SHEET_CHECK_URL = URL?key=ВАШ_ПАРОЛЬ
 *  Проверка: откройте в браузере URL?key=ВАШ_ПАРОЛЬ&date=2027-01-15&time=10:00 – ответ {"ok":true,"busy":false} или true.
 *
 * Скрипт отвечает только «занят» или «свободен». Имена, адреса и другие данные из таблицы он не отдаёт.
 */
const SHEET = '';            // имя листа, например 'Заказы'; пусто = первый лист
const KEY = 'ЗАМЕНИТЕ_МЕНЯ'; // тот же пароль, что в ссылке после ?key=
const GAP_MIN = 120;         // сколько минут нужно между началом двух терминов

// Заголовки столбцов в первой строке таблицы (регистр не важен). Дата и время могут стоять в одном столбце.
const DATE_COLS = ['дата', 'дата и время', 'datum', 'datum und uhrzeit', 'date'];
const TIME_COLS = ['время', 'начало', 'uhrzeit', 'zeit', 'beginn', 'time'];
const STATUS_COLS = ['статус', 'status'];
const CANCELLED = /отмен|скасов|storn|abgesagt|cancel/i; // такие строки не считаются

function doGet(e) {
  const p = (e && e.parameter) || {};
  try {
    if (KEY === 'ЗАМЕНИТЕ_МЕНЯ' || p.key !== KEY) return out_({ ok: false, error: 'key' });
    if (!/^\d{4}-\d{2}-\d{2}$/.test(p.date || '')) return out_({ ok: false, error: 'date' });
    const book = SpreadsheetApp.getActiveSpreadsheet();
    const sheet = SHEET ? book.getSheetByName(SHEET) : book.getSheets()[0];
    if (!sheet) return out_({ ok: false, error: 'sheet' });
    const rows = sheet.getDataRange().getDisplayValues();
    return out_(check_(rows, p.date, p.time || ''));
  } catch (err) {
    return out_({ ok: false, error: 'script' });
  }
}

function out_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}

function check_(rows, date, time) {
  const head = (rows[0] || []).map(h => String(h).trim().toLowerCase());
  const col = names => head.findIndex(h => names.indexOf(h) >= 0);
  const d = col(DATE_COLS), t = col(TIME_COLS), s = col(STATUS_COLS);
  if (d < 0) return { ok: false, error: 'no_date_column' };
  const want = minutes_(time);
  const busy = rows.slice(1).some(r => {
    if (day_(r[d]) !== date || (s >= 0 && CANCELLED.test(r[s]))) return false;
    const at = t >= 0 && minutes_(r[t]) !== null ? minutes_(r[t]) : minutes_(r[d]);
    if (want === null || at === null) return true; // время неизвестно: занят весь день
    return Math.abs(at - want) < GAP_MIN;
  });
  return { ok: true, busy: busy };
}

// «15.01.2027 10:00», «15.1.27» или «2027-01-15» → «2027-01-15»
function day_(v) {
  const x = String(v || '');
  let m = /(\d{4})-(\d{1,2})-(\d{1,2})/.exec(x);
  if (m) return m[1] + '-' + m[2].padStart(2, '0') + '-' + m[3].padStart(2, '0');
  m = /(\d{1,2})[.\/](\d{1,2})[.\/](\d{4}|\d{2})(?!\d)/.exec(x);
  return m ? (m[3].length === 2 ? '20' + m[3] : m[3]) + '-' + m[2].padStart(2, '0') + '-' + m[1].padStart(2, '0') : '';
}

// «10:00» → 600; времени нет → null
function minutes_(v) {
  const m = /(?:^|\D)([01]?\d|2[0-3]):([0-5]\d)/.exec(String(v || ''));
  return m ? Number(m[1]) * 60 + Number(m[2]) : null;
}
