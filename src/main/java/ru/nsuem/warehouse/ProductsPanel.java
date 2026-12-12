package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JSpinner;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import javax.swing.SpinnerNumberModel;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.GridLayout;
import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Locale;

/** Справочник товаров: поиск по началу названия, добавление, изменение, удаление. */
public class ProductsPanel extends JPanel {

    private static final String SELECT =
            "SELECT id, sku AS \"Артикул\", name AS \"Наименование\", category AS \"Категория\", unit AS \"Ед.\", "
                    + "price AS \"Цена\", min_stock AS \"Мин. остаток\", quantity AS \"Остаток\", state AS \"Состояние\" "
                    + "FROM v_stock WHERE lower(name) LIKE ? ORDER BY name";

    private final JTable table = new JTable();
    private final JTextField search = new JTextField(20);

    public ProductsPanel(boolean canEdit) {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(10, 10, 10, 10));

        JLabel head = new JLabel("Товары");
        head.setFont(head.getFont().deriveFont(java.awt.Font.BOLD, 16f));
        JPanel top = new JPanel(new FlowLayout(FlowLayout.LEFT));
        top.add(head);
        top.add(new JLabel("   Поиск по началу названия:"));
        top.add(search);
        JButton find = new JButton("Найти");
        find.addActionListener(e -> reload());
        search.addActionListener(e -> reload());
        top.add(find);
        add(top, BorderLayout.NORTH);

        table.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        table.setAutoCreateRowSorter(true);
        add(new JScrollPane(table), BorderLayout.CENTER);

        JButton add = new JButton("Добавить");
        JButton edit = new JButton("Изменить");
        JButton del = new JButton("Удалить");
        JButton refresh = new JButton("Обновить");
        add.setEnabled(canEdit);
        edit.setEnabled(canEdit);
        del.setEnabled(canEdit);
        add.addActionListener(e -> addProduct());
        edit.addActionListener(e -> editProduct());
        del.addActionListener(e -> deleteProduct());
        refresh.addActionListener(e -> {
            search.setText("");
            reload();
        });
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
            String mask = search.getText().trim().toLowerCase(Locale.ROOT) + "%";
            table.setModel(Util.query(SELECT, mask));
            table.getColumnModel().removeColumn(table.getColumnModel().getColumn(0));
            Util.fitColumns(table);
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private int selectedId() {
        int row = table.getSelectedRow();
        if (row < 0) {
            Util.showInfo(this, "Выберите товар в таблице");
            return -1;
        }
        return ((Number) table.getModel().getValueAt(table.convertRowIndexToModel(row), 0)).intValue();
    }

    private void addProduct() {
        try {
            ProductForm form = new ProductForm(null);
            if (form.show(this, "Новый товар")) {
                try (PreparedStatement ps = Db.get().prepareStatement(
                        "INSERT INTO products (sku, name, category_id, unit, price, min_stock) VALUES (?, ?, ?, ?, ?, ?)")) {
                    form.bind(ps);
                    ps.executeUpdate();
                    reload();
                }
            }
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private void editProduct() {
        int id = selectedId();
        if (id < 0) {
            return;
        }
        try (PreparedStatement ps = Db.get().prepareStatement(
                "SELECT sku, name, category_id, unit, price, min_stock FROM products WHERE id = ?")) {
            ps.setInt(1, id);
            try (ResultSet rs = ps.executeQuery()) {
                if (!rs.next()) {
                    return;
                }
                ProductForm form = new ProductForm(rs);
                if (form.show(this, "Изменение товара")) {
                    try (PreparedStatement up = Db.get().prepareStatement(
                            "UPDATE products SET sku = ?, name = ?, category_id = ?, unit = ?, price = ?, min_stock = ? "
                                    + "WHERE id = ?")) {
                        form.bind(up);
                        up.setInt(7, id);
                        up.executeUpdate();
                        reload();
                    }
                }
            }
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private void deleteProduct() {
        int id = selectedId();
        if (id < 0) {
            return;
        }
        if (JOptionPane.showConfirmDialog(this, "Удалить выбранный товар?", "Подтверждение",
                JOptionPane.YES_NO_OPTION) != JOptionPane.YES_OPTION) {
            return;
        }
        try (PreparedStatement ps = Db.get().prepareStatement("DELETE FROM products WHERE id = ?")) {
            ps.setInt(1, id);
            ps.executeUpdate();
            reload();
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    /** Форма ввода данных товара. */
    private static class ProductForm {
        private final JTextField sku = new JTextField(16);
        private final JTextField name = new JTextField(24);
        private final JComboBox<Util.Item> category = new JComboBox<>();
        private final JTextField unit = new JTextField("шт", 8);
        private final JTextField price = new JTextField("0", 10);
        private final JSpinner minStock = new JSpinner(new SpinnerNumberModel(0, 0, 1_000_000, 1));

        ProductForm(ResultSet current) throws SQLException {
            try (PreparedStatement ps = Db.get().prepareStatement("SELECT id, name FROM categories ORDER BY name");
                 ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    category.addItem(new Util.Item(rs.getInt(1), rs.getString(2)));
                }
            }
            if (current != null) {
                sku.setText(current.getString("sku"));
                name.setText(current.getString("name"));
                unit.setText(current.getString("unit"));
                price.setText(current.getBigDecimal("price").toPlainString());
                minStock.setValue(current.getInt("min_stock"));
                int cid = current.getInt("category_id");
                for (int i = 0; i < category.getItemCount(); i++) {
                    if (category.getItemAt(i).id() == cid) {
                        category.setSelectedIndex(i);
                    }
                }
            }
        }

        boolean show(java.awt.Component parent, String title) {
            while (true) {
                JPanel p = new JPanel(new GridLayout(6, 2, 6, 6));
                p.add(new JLabel("Артикул:"));
                p.add(sku);
                p.add(new JLabel("Наименование:"));
                p.add(name);
                p.add(new JLabel("Категория:"));
                p.add(category);
                p.add(new JLabel("Единица:"));
                p.add(unit);
                p.add(new JLabel("Цена, руб.:"));
                p.add(price);
                p.add(new JLabel("Минимальный остаток:"));
                p.add(minStock);
                int r = JOptionPane.showConfirmDialog(parent, p, title, JOptionPane.OK_CANCEL_OPTION,
                        JOptionPane.PLAIN_MESSAGE);
                if (r != JOptionPane.OK_OPTION) {
                    return false;
                }
                String error = validate();
                if (error == null) {
                    return true;
                }
                Util.showInfo(parent, error);
            }
        }

        private String validate() {
            if (sku.getText().isBlank()) {
                return "Укажите артикул";
            }
            if (name.getText().isBlank()) {
                return "Укажите наименование";
            }
            if (category.getSelectedItem() == null) {
                return "Выберите категорию (сначала добавьте категории)";
            }
            try {
                if (new BigDecimal(price.getText().trim().replace(',', '.')).signum() < 0) {
                    return "Цена не может быть отрицательной";
                }
            } catch (NumberFormatException e) {
                return "Цена должна быть числом";
            }
            return null;
        }

        void bind(PreparedStatement ps) throws SQLException {
            ps.setString(1, sku.getText().trim());
            ps.setString(2, name.getText().trim());
            ps.setInt(3, ((Util.Item) category.getSelectedItem()).id());
            ps.setString(4, unit.getText().trim().isEmpty() ? "шт" : unit.getText().trim());
            ps.setBigDecimal(5, new BigDecimal(price.getText().trim().replace(',', '.')));
            ps.setInt(6, (Integer) minStock.getValue());
        }
    }
}
