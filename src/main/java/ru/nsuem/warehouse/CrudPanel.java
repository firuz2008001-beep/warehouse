package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.GridLayout;
import java.sql.PreparedStatement;
import java.sql.SQLException;

/**
 * Универсальная панель справочника с добавлением, изменением и удалением.
 * Запрос выборки должен возвращать столбец id первым, затем редактируемые поля.
 */
public class CrudPanel extends JPanel {

    private final String selectSql;
    private final String insertSql;
    private final String updateSql;
    private final String deleteSql;
    private final String[] labels;
    private final JTable table = new JTable();

    public CrudPanel(String title, String selectSql, String insertSql, String updateSql, String deleteSql,
                     String[] labels, boolean canAdd, boolean canEdit) {
        this.selectSql = selectSql;
        this.insertSql = insertSql;
        this.updateSql = updateSql;
        this.deleteSql = deleteSql;
        this.labels = labels;
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(10, 10, 10, 10));

        JLabel head = new JLabel(title);
        head.setFont(head.getFont().deriveFont(java.awt.Font.BOLD, 16f));
        add(head, BorderLayout.NORTH);

        table.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        table.setAutoCreateRowSorter(true);
        add(new JScrollPane(table), BorderLayout.CENTER);

        JButton add = new JButton("Добавить");
        JButton edit = new JButton("Изменить");
        JButton del = new JButton("Удалить");
        JButton refresh = new JButton("Обновить");
        add.setEnabled(canAdd);
        edit.setEnabled(canEdit);
        del.setEnabled(canEdit);
        add.addActionListener(e -> addRecord());
        edit.addActionListener(e -> editRecord());
        del.addActionListener(e -> deleteRecord());
        refresh.addActionListener(e -> reload());
        JPanel buttons = new JPanel(new FlowLayout(FlowLayout.LEFT));
        buttons.add(add);
        buttons.add(edit);
        buttons.add(del);
        buttons.add(refresh);
        add(buttons, BorderLayout.SOUTH);
        reload();
    }

    public final void reload() {
        try {
            table.setModel(Util.query(selectSql));
            // столбец id скрыт, но остаётся в модели
            table.getColumnModel().removeColumn(table.getColumnModel().getColumn(0));
            Util.fitColumns(table);
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private String[] askValues(String title, String[] initial) {
        JTextField[] fields = new JTextField[labels.length];
        JPanel p = new JPanel(new GridLayout(labels.length, 2, 6, 6));
        for (int i = 0; i < labels.length; i++) {
            fields[i] = new JTextField(initial == null ? "" : initial[i], 24);
            p.add(new JLabel(labels[i] + ":"));
            p.add(fields[i]);
        }
        int r = JOptionPane.showConfirmDialog(this, p, title, JOptionPane.OK_CANCEL_OPTION, JOptionPane.PLAIN_MESSAGE);
        if (r != JOptionPane.OK_OPTION) {
            return null;
        }
        String[] values = new String[labels.length];
        for (int i = 0; i < values.length; i++) {
            values[i] = fields[i].getText().trim();
        }
        if (values[0].isEmpty()) {
            Util.showInfo(this, "Поле «" + labels[0] + "» обязательно для заполнения");
            return null;
        }
        return values;
    }

    private void addRecord() {
        String[] v = askValues("Добавление", null);
        if (v != null) {
            execute(insertSql, v, null);
        }
    }

    private void editRecord() {
        int row = table.getSelectedRow();
        if (row < 0) {
            Util.showInfo(this, "Выберите запись в таблице");
            return;
        }
        int m = table.convertRowIndexToModel(row);
        String[] initial = new String[labels.length];
        for (int i = 0; i < labels.length; i++) {
            Object val = table.getModel().getValueAt(m, i + 1);
            initial[i] = val == null ? "" : val.toString();
        }
        String[] v = askValues("Изменение", initial);
        if (v != null) {
            execute(updateSql, v, table.getModel().getValueAt(m, 0));
        }
    }

    private void deleteRecord() {
        int row = table.getSelectedRow();
        if (row < 0) {
            Util.showInfo(this, "Выберите запись в таблице");
            return;
        }
        if (JOptionPane.showConfirmDialog(this, "Удалить выбранную запись?", "Подтверждение",
                JOptionPane.YES_NO_OPTION) != JOptionPane.YES_OPTION) {
            return;
        }
        int m = table.convertRowIndexToModel(row);
        try (PreparedStatement ps = Db.get().prepareStatement(deleteSql)) {
            ps.setObject(1, table.getModel().getValueAt(m, 0));
            ps.executeUpdate();
            reload();
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private void execute(String sql, String[] values, Object id) {
        try (PreparedStatement ps = Db.get().prepareStatement(sql)) {
            for (int i = 0; i < values.length; i++) {
                ps.setString(i + 1, values[i].isEmpty() ? null : values[i]);
            }
            if (id != null) {
                ps.setObject(values.length + 1, id);
            }
            ps.executeUpdate();
            reload();
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }
}
