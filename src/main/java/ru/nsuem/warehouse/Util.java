package ru.nsuem.warehouse;

import javax.swing.JOptionPane;
import javax.swing.JTable;
import javax.swing.table.DefaultTableModel;
import java.awt.Component;
import java.awt.FontMetrics;
import java.io.BufferedWriter;
import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.SQLException;
import java.util.Vector;

/** Вспомогательные методы: запросы, сообщения об ошибках, экспорт. */
public final class Util {

    private Util() {
    }

    /** Выполняет SELECT с параметрами и возвращает неизменяемую модель таблицы. */
    public static DefaultTableModel query(String sql, Object... params) throws SQLException {
        try (PreparedStatement ps = Db.get().prepareStatement(sql)) {
            for (int i = 0; i < params.length; i++) {
                ps.setObject(i + 1, params[i]);
            }
            try (ResultSet rs = ps.executeQuery()) {
                return toModel(rs);
            }
        }
    }

    private static DefaultTableModel toModel(ResultSet rs) throws SQLException {
        ResultSetMetaData md = rs.getMetaData();
        int n = md.getColumnCount();
        Vector<String> names = new Vector<>();
        for (int i = 1; i <= n; i++) {
            names.add(md.getColumnLabel(i));
        }
        Vector<Vector<Object>> rows = new Vector<>();
        while (rs.next()) {
            Vector<Object> row = new Vector<>();
            for (int i = 1; i <= n; i++) {
                row.add(rs.getObject(i));
            }
            rows.add(row);
        }
        return new DefaultTableModel(rows, names) {
            @Override
            public boolean isCellEditable(int row, int column) {
                return false;
            }
        };
    }

    /** Понятное сообщение из исключения СУБД (первая строка без префикса ERROR). */
    public static String message(Exception e) {
        String m = e.getMessage();
        if (m == null) {
            return e.toString();
        }
        int nl = m.indexOf('\n');
        if (nl > 0) {
            m = m.substring(0, nl);
        }
        if (m.startsWith("ERROR: ")) {
            m = m.substring(7);
        }
        if (m.contains("permission denied")) {
            return "Недостаточно прав для этой операции (" + m + ")";
        }
        if (m.contains("violates foreign key")) {
            return "Запись используется в других таблицах и не может быть удалена";
        }
        if (m.contains("duplicate key")) {
            return "Запись с такими данными уже существует";
        }
        return m;
    }

    public static void showError(Component parent, Exception e) {
        JOptionPane.showMessageDialog(parent, message(e), "Ошибка", JOptionPane.ERROR_MESSAGE);
    }

    public static void showInfo(Component parent, String text) {
        JOptionPane.showMessageDialog(parent, text, "Сообщение", JOptionPane.INFORMATION_MESSAGE);
    }

    /** Подбирает ширину столбцов по содержимому (не шире 380 пикселей). */
    public static void fitColumns(JTable t) {
        FontMetrics fm = t.getFontMetrics(t.getFont());
        for (int c = 0; c < t.getColumnCount(); c++) {
            int w = fm.stringWidth(String.valueOf(t.getColumnName(c))) + 28;
            for (int r = 0; r < Math.min(t.getRowCount(), 200); r++) {
                Object v = t.getValueAt(r, c);
                if (v != null) {
                    w = Math.max(w, fm.stringWidth(v.toString()) + 18);
                }
            }
            t.getColumnModel().getColumn(c).setPreferredWidth(Math.min(w, 380));
        }
    }

    /** Экспорт таблицы в CSV (UTF-8 с BOM, разделитель - точка с запятой, открывается в Excel). */
    public static void exportCsv(JTable table, File file) throws IOException {
        try (BufferedWriter w = Files.newBufferedWriter(file.toPath(), StandardCharsets.UTF_8)) {
            w.write('﻿');
            int cols = table.getColumnCount();
            StringBuilder sb = new StringBuilder();
            for (int c = 0; c < cols; c++) {
                if (c > 0) {
                    sb.append(';');
                }
                sb.append(quote(table.getColumnName(c)));
            }
            w.write(sb.toString());
            w.newLine();
            for (int r = 0; r < table.getRowCount(); r++) {
                sb.setLength(0);
                for (int c = 0; c < cols; c++) {
                    if (c > 0) {
                        sb.append(';');
                    }
                    Object v = table.getValueAt(r, c);
                    sb.append(quote(v == null ? "" : v.toString()));
                }
                w.write(sb.toString());
                w.newLine();
            }
        }
    }

    private static String quote(String s) {
        return "\"" + s.replace("\"", "\"\"") + "\"";
    }

    /** Элемент выпадающего списка: код и подпись. */
    public record Item(int id, String title) {
        @Override
        public String toString() {
            return title;
        }
    }
}
