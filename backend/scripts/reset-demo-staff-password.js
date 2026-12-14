require('dotenv').config();
const bcrypt = require('bcryptjs');
const { Pool } = require('pg');

const DEMO_STAFF_ACCOUNTS = [
  { email: 'taixe@xetruong.vn', vaiTro: 'TAI_XE' },
  { email: 'baomau@xetruong.vn', vaiTro: 'BAO_MAU' },
];

function validateNewPassword(password) {
  if (typeof password !== 'string' || password.length < 8) {
    throw new Error('Mat khau demo phai co it nhat 8 ky tu');
  }
  if (Buffer.byteLength(password, 'utf8') > 72) {
    throw new Error('Mat khau demo khong duoc vuot qua 72 byte');
  }
}

function isAllowedAccount(email, vaiTro) {
  return DEMO_STAFF_ACCOUNTS.some(
    (account) => account.email === email && account.vaiTro === vaiTro,
  );
}

async function main() {
  const dryRun = process.argv.includes('--dry-run');
  const password = process.env.DEMO_STAFF_PASSWORD || '12345678';
  validateNewPassword(password);

  if (!dryRun && process.env.ALLOW_DEMO_PASSWORD_RESET !== 'true') {
    throw new Error('Thieu ALLOW_DEMO_PASSWORD_RESET=true de thay doi mat khau');
  }

  const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl:
      process.env.DATABASE_SSL === 'disable'
        ? false
        : { rejectUnauthorized: true },
  });
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const emails = DEMO_STAFF_ACCOUNTS.map((account) => account.email);
    const ketQua = await client.query(
      `SELECT id, email, vai_tro, dang_hoat_dong, mat_khau_hash
       FROM nguoi_dung
       WHERE email = ANY($1::text[])
       FOR UPDATE`,
      [emails],
    );

    if (ketQua.rows.length !== DEMO_STAFF_ACCOUNTS.length) {
      throw new Error('Khong tim thay du hai tai khoan demo nhan su');
    }

    const hash = await bcrypt.hash(password, 10);
    const ketLuan = [];
    for (const account of DEMO_STAFF_ACCOUNTS) {
      const row = ketQua.rows.find((item) => item.email === account.email);
      if (!row || row.vai_tro !== account.vaiTro) {
        throw new Error(`Vai tro tai khoan ${account.email} khong khop`);
      }
      const alreadyMatches = await bcrypt.compare(password, row.mat_khau_hash);
      ketLuan.push({
        email: account.email,
        vaiTro: account.vaiTro,
        activeBefore: row.dang_hoat_dong,
        alreadyMatches,
        willActivate: row.dang_hoat_dong !== true,
      });

      if (!dryRun) {
        await client.query(
          `UPDATE nguoi_dung
           SET mat_khau_hash = $1, dang_hoat_dong = TRUE
           WHERE id = $2 AND vai_tro = $3`,
          [hash, row.id, account.vaiTro],
        );
      }
    }

    await client.query(dryRun ? 'ROLLBACK' : 'COMMIT');
    console.log(
      JSON.stringify(
        { dryRun, passwordChanged: !dryRun, accounts: ketLuan },
        null,
        2,
      ),
    );
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
    await pool.end();
  }
}

if (require.main === module) {
  main().catch((error) => {
    console.error('Loi reset mat khau demo:', error.message || error);
    process.exitCode = 1;
  });
}

module.exports = {
  DEMO_STAFF_ACCOUNTS,
  isAllowedAccount,
  validateNewPassword,
};
