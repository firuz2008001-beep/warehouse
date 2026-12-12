package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JSpinner;
import javax.swing.JTextField;
import javax.swing.SpinnerNumberModel;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.Frame;
import java.awt.GridLayout;
import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;

/** Форма оформления прихода или расхода. Запись выполняется хранимой процедурой register_movement. */
public class MovementDialog extends JDialog {

    private final JComboBox<Util.Item> product = new JComboBox<>();
    private final JComboBox<String> type = new JComboBox<>(new String[]{"Приход", "Расход"});
    private final JSpinner qty = new JSpinner(new SpinnerNumberModel(1, 1, 1_000_000, 1));
    private final JComboBox<Util.Item> supplier = new JComboBox<>();
    private final JTextField price = new JTextField(10);
    private final JTextField comment = new JTextField(24);
    private final Runnable onDone;

    public MovementDialog(Frame owner, Runnable onDone) throws SQLException {
        super(owner, "Оформление прихода / расхода", true);
        this.onDone = onDone;
        load();

        JPanel form = new JPanel(new GridLayout(6, 2, 6, 6));
        form.setBorder(BorderFactory.createEmptyBorder(12, 12, 6, 12));
        form.add(new JLabel("Товар:"));
        form.add(product);
        form.add(new JLabel("Операция:"));
        form.add(type);
        form.add(new JLabel("Количество:"));
        form.add(qty);
        form.add(new JLabel("Поставщик (для прихода):"));
        form.add(supplier);
        form.add(new JLabel("Цена (пусто - текущая):"));
        form.add(price);
        form.add(new JLabel("Комментарий:"));
        form.add(comment);

        type.addActionListener(e -> supplier.setEnabled(type.getSelectedIndex() == 0));

        JButton ok = new JButton("Оформить");
        JButton cancel = new JButton("Закрыть");
        ok.addActionListener(e -> submit());
        cancel.addActionListener(e -> dispose());
        JPanel buttons = new JPanel(new FlowLayout(FlowLayout.RIGHT));
        buttons.add(ok);
        buttons.add(cancel);

        setLayout(new BorderLayout());
        add(form, BorderLayout.CENTER);
        add(buttons, BorderLayout.SOUTH);
        pack();
        setLocationRelativeTo(owner);
    }

    private void load() throws SQLException {
        try (PreparedStatement ps = Db.get().prepareStatement(
                "SELECT id, sku || ' - ' || name || ' (остаток ' || quantity || ')' FROM products ORDER BY name");
             ResultSet rs = ps.executeQuery()) {
            while (rs.next()) {
                product.addItem(new Util.Item(rs.getInt(1), rs.getString(2)));
            }
        }
        supplier.addItem(new Util.Item(0, "- не указан -"));
        try (PreparedStatement ps = Db.get().prepareStatement("SELECT id, name FROM suppliers ORDER BY name");
             ResultSet rs = ps.executeQuery()) {
            while (rs.next()) {
                supplier.addItem(new Util.Item(rs.getInt(1), rs.getString(2)));
            }
        }
    }

    private void submit() {
        if (product.getSelectedItem() == null) {
            Util.showInfo(this, "Нет товаров для операции");
            return;
        }
        BigDecimal p = null;
        if (!price.getText().isBlank()) {
            try {
                p = new BigDecimal(price.getText().trim().replace(',', '.'));
            } catch (NumberFormatException e) {
                Util.showInfo(this, "Цена должна быть числом");
                return;
            }
        }
        boolean income = type.getSelectedIndex() == 0;
        Util.Item sup = (Util.Item) supplier.getSelectedItem();
        try (PreparedStatement ps = Db.get().prepareStatement("CALL register_movement(?, ?, ?, ?, ?, ?)")) {
            ps.setInt(1, ((Util.Item) product.getSelectedItem()).id());
            ps.setString(2, income ? "IN" : "OUT");
            ps.setInt(3, (Integer) qty.getValue());
            if (income && sup != null && sup.id() > 0) {
                ps.setInt(4, sup.id());
            } else {
                ps.setNull(4, Types.INTEGER);
            }
            if (p == null) {
                ps.setNull(5, Types.NUMERIC);
            } else {
                ps.setBigDecimal(5, p);
            }
            if (comment.getText().isBlank()) {
                ps.setNull(6, Types.VARCHAR);
            } else {
                ps.setString(6, comment.getText().trim());
            }
            ps.execute();
            Util.showInfo(this, "Операция оформлена");
            onDone.run();
            dispose();
        } catch (SQLException ex) {
            // сообщения триггеров (например, нехватка товара) показываются как есть
            Util.showError(this, ex);
        }
    }
}
