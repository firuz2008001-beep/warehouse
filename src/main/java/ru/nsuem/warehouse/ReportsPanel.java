package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JFileChooser;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.print.PrinterException;
import java.io.File;
import java.io.IOException;
import java.sql.SQLException;
import java.text.MessageFormat;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.List;

/** Отчёты: выбор отчёта, период, вывод на экран, печать и экспорт в CSV. */
public class ReportsPanel extends JPanel {

    /** Описание отчёта: название, SQL, признак периода и допустимость для гостя. */
    private record ReportDef(String title, String sql, boolean period, boolean guestAllowed) {
        @Override
        public String toString() {
            return title;
        }
    }

    private static final List<ReportDef> ALL = List.of(
            new ReportDef("Остатки на складе",
                    "SELECT sku AS \"Артикул\", name AS \"Наименование\", category AS \"Категория\", unit AS \"Ед.\", "
                            + "price AS \"Цена\", quantity AS \"Остаток\", min_stock AS \"Мин.\", "
                            + "total_value AS \"Стоимость\", state AS \"Состояние\" "
                            + "FROM v_stock ORDER BY category, name", false, true),
            new ReportDef("Сводка по категориям",
                    "SELECT category AS \"Категория\", products_cnt AS \"Товаров\", "
                            + "total_qty AS \"Единиц на складе\", total_value AS \"Стоимость\" "
                            + "FROM rpt_stock_by_category()", false, true),
            new ReportDef("Товары ниже минимального остатка",
                    "SELECT sku AS \"Артикул\", name AS \"Наименование\", category AS \"Категория\", "
                            + "quantity AS \"Остаток\", min_stock AS \"Мин.\", shortage AS \"Не хватает\" "
                            + "FROM fn_low_stock()", false, true),
            new ReportDef("Движения за период",
                    "SELECT moved_at AS \"Дата и время\", sku AS \"Артикул\", product AS \"Товар\", "
                            + "move_type AS \"Тип\", qty AS \"Кол-во\", unit_price AS \"Цена\", amount AS \"Сумма\", "
                            + "supplier AS \"Поставщик\", performed_by AS \"Оформил\" "
                            + "FROM rpt_movements(?::date, ?::date)", true, false),
            new ReportDef("Оборот по поставщикам за период",
                    "SELECT supplier AS \"Поставщик\", receipts_cnt AS \"Приходов\", total_qty AS \"Единиц\", "
                            + "total_amount AS \"Сумма\" FROM rpt_supplier_turnover(?::date, ?::date)", true, false)
    );

    private final JComboBox<ReportDef> reports = new JComboBox<>();
    private final JTextField from = new JTextField(LocalDate.now().withDayOfMonth(1).toString(), 9);
    private final JTextField to = new JTextField(LocalDate.now().toString(), 9);
    private final JTable table = new JTable();

    public ReportsPanel(boolean guest, int preselect) {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(10, 10, 10, 10));

        List<ReportDef> available = new ArrayList<>();
        for (ReportDef d : ALL) {
            if (!guest || d.guestAllowed()) {
                available.add(d);
            }
        }
        available.forEach(reports::addItem);
        if (preselect >= 0 && preselect < ALL.size() && available.contains(ALL.get(preselect))) {
            reports.setSelectedItem(ALL.get(preselect));
        }

        JPanel top = new JPanel(new FlowLayout(FlowLayout.LEFT));
        top.add(new JLabel("Отчёт:"));
        top.add(reports);
        top.add(new JLabel("  с"));
        top.add(from);
        top.add(new JLabel("по"));
        top.add(to);
        JButton run = new JButton("Сформировать");
        run.addActionListener(e -> run());
        top.add(run);
        add(top, BorderLayout.NORTH);

        table.setAutoCreateRowSorter(true);
        add(new JScrollPane(table), BorderLayout.CENTER);

        JButton print = new JButton("Печать");
        JButton csv = new JButton("Экспорт в CSV");
        print.addActionListener(e -> print());
        csv.addActionListener(e -> export());
        JPanel bottom = new JPanel(new FlowLayout(FlowLayout.LEFT));
        bottom.add(print);
        bottom.add(csv);
        bottom.add(new JLabel("  Даты в формате ГГГГ-ММ-ДД (для отчётов за период)"));
        add(bottom, BorderLayout.SOUTH);

        reports.addActionListener(e -> {
            from.setEnabled(current().period());
            to.setEnabled(current().period());
        });
        from.setEnabled(current().period());
        to.setEnabled(current().period());
        run();
    }

    private ReportDef current() {
        return (ReportDef) reports.getSelectedItem();
    }

    private void run() {
        ReportDef d = current();
        if (d == null) {
            return;
        }
        try {
            if (d.period()) {
                LocalDate f = LocalDate.parse(from.getText().trim());
                LocalDate t = LocalDate.parse(to.getText().trim());
                if (t.isBefore(f)) {
                    Util.showInfo(this, "Дата окончания не может быть раньше даты начала");
                    return;
                }
                table.setModel(Util.query(d.sql(), java.sql.Date.valueOf(f), java.sql.Date.valueOf(t)));
            } else {
                table.setModel(Util.query(d.sql()));
            }
            Util.fitColumns(table);
        } catch (DateTimeParseException e) {
            Util.showInfo(this, "Введите даты в формате ГГГГ-ММ-ДД, например 2026-12-01");
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private void print() {
        try {
            String title = current() + (current().period() ? " (" + from.getText() + " - " + to.getText() + ")" : "");
            table.print(JTable.PrintMode.FIT_WIDTH, new MessageFormat(title), new MessageFormat("Страница {0}"));
        } catch (PrinterException e) {
            Util.showInfo(this, "Не удалось напечатать: " + e.getMessage());
        }
    }

    private void export() {
        JFileChooser ch = new JFileChooser();
        ch.setSelectedFile(new File("otchet.csv"));
        if (ch.showSaveDialog(this) == JFileChooser.APPROVE_OPTION) {
            try {
                Util.exportCsv(table, ch.getSelectedFile());
                Util.showInfo(this, "Файл сохранён: " + ch.getSelectedFile().getAbsolutePath());
            } catch (IOException e) {
                Util.showInfo(this, "Не удалось сохранить файл: " + e.getMessage());
            }
        }
    }
}
