/// Layout of the project Profit & Loss statement, copied from the web
/// (erp-frontend/src/config/profitLoss.config.js). The server sends only the
/// figures, by code.
class PlRow {
  final String ref, title;
  final String? code;
  final List<PlRow> children;
  const PlRow(this.ref, this.title, {this.code, this.children = const []});
}

const plRows = <PlRow>[
  PlRow('A', 'SALE', children: [
    PlRow('A.1', 'Certified Invoice sale', code: 'CRIN'),
    PlRow('A.2', 'Certified but Hold', code: 'CRHL'),
    PlRow('A.3', 'Certified Ammendment Pending', code: 'CRAP'),
    PlRow('A.4', 'Work Done Uncertified Ammendment Pending', code: 'UCAP'),
    PlRow('A.5', 'Job Work in Progress', code: 'WIPS'),
    PlRow('A.6', 'Head Office Bearing Share', code: 'INOC'),
    PlRow('A.7', 'Other Income', code: 'OTHI'),
  ]),
  PlRow('B', 'Expenses', children: [
    PlRow('B.1', 'Direct Expenses', children: [
      PlRow('B.1.1', 'Composite Work Charges', code: 'DRCW'),
      PlRow('B.1.2', 'Consumable Materials', code: 'DRMC'),
      PlRow('B.1.3', 'Diesel & Others Fuels', code: 'DRFD'),
      PlRow('B.1.4', 'Hardware Materials', code: 'DRMH'),
      PlRow('B.1.5', 'Uniform & Safety Materials', code: 'DRUS'),
      PlRow('B.1.6', 'Machinery Rental/Hire Charges', code: 'DRMR'),
      PlRow('B.1.7', 'PRW Work Charges', code: 'DRLC'),
      PlRow('B.1.8', 'Lumsum Work Charges', code: 'DRLS'),
      PlRow('B.1.9', 'Shuttering Materials', code: 'DRMS'),
    ]),
    PlRow('B.2', 'Indirect Expenses', children: [
      PlRow('B.2.1', 'Project Overhead', children: [
        PlRow('B.2.1.1', 'Assets Depreciation Charges', code: 'IRDC'),
        PlRow('B.2.1.2', 'Assets Rental Charges', code: 'IRAD'),
        PlRow('B.2.1.3', 'Electricity & Water', code: 'IRLE'),
        PlRow('B.2.1.4', 'Food at Site Office', code: 'IRFS'),
        PlRow('B.2.1.5', 'Machinery Repair & Maintenance', code: 'IRMR'),
        PlRow('B.2.1.6', 'Materials Loading & Unloading', code: 'IRLU'),
        PlRow('B.2.1.7', 'Materials Transport Charges', code: 'IRMT'),
        PlRow('B.2.1.8', 'Printing & Stationery', code: 'IRPS'),
        PlRow('B.2.1.9', 'Scrap & Demolition for Defective work', code: 'IRSD'),
        PlRow('B.2.1.10', 'Site Infra Materials', code: 'IRIM'),
        PlRow('B.2.1.11', 'Site Infra Work Charges', code: 'IRIL'),
        PlRow('B.2.1.12', 'Site Office Maintenance', code: 'IRFM'),
        PlRow('B.2.1.13', 'Hand Tools & Tackles', code: 'IRTT'),
        PlRow('B.2.1.14', 'Worker Hospitality & Hygiene', code: 'IRLH'),
        PlRow('B.2.1.15', 'Worker Mobilization Expenses', code: 'IRLM'),
        PlRow('B.2.1.16', 'Worker Tifin & Foods', code: 'IRLT'),
      ]),
      PlRow('B.2.2', 'Employee Overhead', children: [
        PlRow('B.2.2.1', 'Food Exp. at Guest House', code: 'IOFM'),
        PlRow('B.2.2.2', 'House Rent & Electricity', code: 'IOHR'),
        PlRow('B.2.2.3', 'Medical & Hospitalization', code: 'IOME'),
        PlRow('B.2.2.4', 'Miscellaneous Expenses', code: 'IOMS'),
        PlRow('B.2.2.5', 'Mobile & Internet', code: 'IOMB'),
        PlRow('B.2.2.6', 'Staff Salary & Bonus', code: 'IOSS'),
        PlRow('B.2.2.7', 'Staff Vehicles Running', code: 'IOVR'),
        PlRow('B.2.2.8', 'Tour & Travelling', code: 'IOTV'),
      ]),
      PlRow('B.2.3', 'Office Overhead', children: [
        PlRow('B.2.3.1', 'Head Office Expenses', code: 'IOCR'),
        PlRow('B.2.3.2', 'Bank Charges', code: 'CRBC'),
        PlRow('B.2.3.3', 'Business Development', code: 'CRBD'),
        PlRow('B.2.3.4', 'Consultancy Charges', code: 'CRCC'),
        PlRow('B.2.3.5', 'Director Remonaration', code: 'CRDR'),
        PlRow('B.2.3.6', 'Employee Insurance', code: 'CRES'),
        PlRow('B.2.3.7', 'Insurance Charges', code: 'CRIC'),
        PlRow('B.2.3.8', 'Interest Paid', code: 'CRIP'),
        PlRow('B.2.3.9', 'Legal Charges', code: 'CRLC'),
        PlRow('B.2.3.10', 'Provident Fund', code: 'CRPF'),
        PlRow('B.2.3.11', 'Income Tax Paid', code: 'CRIT'),
      ]),
      PlRow('B.2.4', 'Other Expenses', code: 'OTHX'),
    ]),
  ]),
];
